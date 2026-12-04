/*
 * awdl_probe: nl80211 probes for AWDL feasibility.
 *   tx  <ifname> <freq> <da> <ta> [count]   send AWDL-style action frames, report TX status/ACK
 *   rx  <ifname> <seconds>                  register for 7f:00:17:f2 action frames and dump them
 */
#include <errno.h>
#include <net/if.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/socket.h>
#include <linux/if_packet.h>
#include <linux/if_ether.h>
#include <arpa/inet.h>
#include <linux/nl80211.h>
#include <netlink/genl/ctrl.h>
#include <netlink/genl/genl.h>
#include <netlink/netlink.h>

static int fam;
static int done, acked, got_status;
static unsigned long long want_cookie;

static int parse_mac(const char *s, unsigned char *m) {
	return sscanf(s, "%hhx:%hhx:%hhx:%hhx:%hhx:%hhx", &m[0], &m[1], &m[2], &m[3], &m[4], &m[5]) == 6 ? 0 : -1;
}

static void hexdump(const unsigned char *p, int n) {
	for (int i = 0; i < n; i++) printf("%02x%s", p[i], (i % 32 == 31) ? "\n  " : " ");
	printf("\n");
}

static int ack_cb(struct nl_msg *m, void *a) { (void)m; *(int *)a = 0; return NL_STOP; }
static int fin_cb(struct nl_msg *m, void *a) { (void)m; *(int *)a = 0; return NL_SKIP; }
static int err_cb(struct sockaddr_nl *n, struct nlmsgerr *e, void *a) { (void)n; *(int *)a = e->error; return NL_STOP; }

static int nmsgs;
static int frame_cmd_cb(struct nl_msg *msg, void *arg) {
	(void)arg;
	nmsgs++;
	if (getenv("VERBOSE")) printf("nlmsg cmd=%d\n", ((struct genlmsghdr *)nlmsg_data(nlmsg_hdr(msg)))->cmd);
	struct genlmsghdr *g = nlmsg_data(nlmsg_hdr(msg));
	struct nlattr *tb[NL80211_ATTR_MAX + 1];
	nla_parse(tb, NL80211_ATTR_MAX, genlmsg_attrdata(g, 0), genlmsg_attrlen(g, 0), NULL);
	if (g->cmd == NL80211_CMD_FRAME && tb[NL80211_ATTR_COOKIE]) {
		want_cookie = nla_get_u64(tb[NL80211_ATTR_COOKIE]);
	} else if (g->cmd == NL80211_CMD_FRAME_TX_STATUS) {
		unsigned long long c = tb[NL80211_ATTR_COOKIE] ? nla_get_u64(tb[NL80211_ATTR_COOKIE]) : 0;
		printf("  tx_status cookie=%llx ack=%d\n", c, tb[NL80211_ATTR_ACK] ? 1 : 0);
		got_status = 1;
		acked = tb[NL80211_ATTR_ACK] ? 1 : 0;
	} else if (g->cmd == NL80211_CMD_FRAME) {
		int freq = tb[NL80211_ATTR_WIPHY_FREQ] ? nla_get_u32(tb[NL80211_ATTR_WIPHY_FREQ]) : 0;
		int sig = tb[NL80211_ATTR_RX_SIGNAL_DBM] ? (int)nla_get_u32(tb[NL80211_ATTR_RX_SIGNAL_DBM]) : 0;
		if (tb[NL80211_ATTR_FRAME]) {
			int n = nla_len(tb[NL80211_ATTR_FRAME]);
			printf("rx freq=%d sig=%d len=%d\n  ", freq, sig, n);
			hexdump(nla_data(tb[NL80211_ATTR_FRAME]), n > 96 ? 96 : n);
		}
	}
	return NL_SKIP;
}

static int run(struct nl_sock *s, struct nl_msg *m) {
	int err = 1;
	struct nl_cb *cb = nl_cb_alloc(NL_CB_DEFAULT);
	nl_cb_set(cb, NL_CB_VALID, NL_CB_CUSTOM, frame_cmd_cb, NULL);
	nl_cb_set(cb, NL_CB_ACK, NL_CB_CUSTOM, ack_cb, &err);
	nl_cb_set(cb, NL_CB_FINISH, NL_CB_CUSTOM, fin_cb, &err);
	nl_cb_err(cb, NL_CB_CUSTOM, err_cb, &err);
	if (nl_send_auto(s, m) < 0) { nl_cb_put(cb); return -EIO; }
	while (err > 0) nl_recvmsgs(s, cb);
	nl_cb_put(cb);
	return err;
}

static struct nl_sock *open_sock(void) {
	struct nl_sock *s = nl_socket_alloc();
	if (!s || genl_connect(s)) { fprintf(stderr, "genl_connect failed\n"); exit(1); }
	fam = genl_ctrl_resolve(s, "nl80211");
	if (fam < 0) { fprintf(stderr, "nl80211 not found\n"); exit(1); }
	return s;
}

static unsigned char bssid[6] = {0x00, 0x25, 0x00, 0xff, 0x94, 0x73};
static int build_probe(unsigned char *f, const unsigned char *da, const unsigned char *ta, unsigned seq) {
	static const unsigned char tail[] = {0x00, 0x00, 0x01, 0x08, 0x8c, 0x12, 0x98, 0x24, 0xb0, 0x48, 0x60, 0x6c};
	int n = 0;
	f[n++] = 0x40; f[n++] = 0x00; f[n++] = 0; f[n++] = 0;
	memcpy(f + n, da, 6); n += 6;
	memcpy(f + n, ta, 6); n += 6;
	memcpy(f + n, da, 6); n += 6;
	f[n++] = (seq << 4) & 0xff; f[n++] = (seq >> 4) & 0xff;
	memcpy(f + n, tail, sizeof(tail)); n += sizeof(tail);
	return n;
}
static int build_awdl(unsigned char *f, const unsigned char *da, const unsigned char *ta, unsigned seq) {
	int n = 0;
	if (getenv("PROBE")) return build_probe(f, da, ta, seq);
	f[n++] = 0xd0; f[n++] = 0x00;           /* action */
	f[n++] = 0x00; f[n++] = 0x00;           /* duration */
	memcpy(f + n, da, 6); n += 6;
	memcpy(f + n, ta, 6); n += 6;
	memcpy(f + n, bssid, 6); n += 6;
	f[n++] = (seq << 4) & 0xff; f[n++] = (seq >> 4) & 0xff;
	f[n++] = 0x7f;                          /* vendor specific */
	f[n++] = 0x00; f[n++] = 0x17; f[n++] = 0xf2;
	f[n++] = 0x08;                          /* AWDL */
	f[n++] = 0x10;                          /* version 1.0 */
	f[n++] = 0x00;                          /* subtype: PSF */
	f[n++] = 0x00;                          /* reserved */
	unsigned t = (unsigned)time(NULL);
	memcpy(f + n, &t, 4); n += 4;           /* phy tx time */
	memcpy(f + n, &t, 4); n += 4;           /* target tx time */
	/* TLV 0x04 sync params, dummy 4 bytes, enough to be recognisable */
	f[n++] = 0x04; f[n++] = 0x04; f[n++] = 0x00;
	f[n++] = 0x95; f[n++] = 0x00; f[n++] = 0x00; f[n++] = 0x00;
	return n;
}

static int raw;
static int do_tx(int argc, char **argv) {
	if (argc < 6) return 2;
	int ifidx = if_nametoindex(argv[2]);
	int freq = atoi(argv[3]);
	unsigned char da[6], ta[6], f[256];
	if (!ifidx || parse_mac(argv[4], da) || parse_mac(argv[5], ta)) { fprintf(stderr, "bad args\n"); return 2; }
	int count = argc > 6 ? atoi(argv[6]) : 5;
	if (argc > 7 && parse_mac(argv[7], bssid)) return 2;
	int nowait = getenv("NOOFFCHAN") != NULL;
	struct nl_sock *s = open_sock();
	struct nl_sock *ev = open_sock();
	int grp = genl_ctrl_resolve_grp(ev, "nl80211", "mlme");
	nl_socket_add_membership(ev, grp);
	nl_socket_disable_seq_check(ev);
	nl_socket_set_nonblocking(ev);
	struct nl_cb *ecb = nl_cb_alloc(NL_CB_DEFAULT);
	nl_cb_set(ecb, NL_CB_VALID, NL_CB_CUSTOM, frame_cmd_cb, NULL);
	int nack = 0, nstat = 0;
	for (int i = 0; i < count; i++) {
		int n = build_awdl(f, da, ta, i);
		struct nl_msg *m = nlmsg_alloc();
		if (raw) {
			unsigned char vb[300];
			vb[0] = freq & 0xff; vb[1] = (freq >> 8) & 0xff; vb[2] = vb[3] = 0;
			vb[4] = 0;
			memcpy(vb + 5, f, n);
			genlmsg_put(m, 0, 0, fam, 0, 0, NL80211_CMD_VENDOR, 0);
			nla_put_u32(m, NL80211_ATTR_IFINDEX, ifidx);
			nla_put_u32(m, NL80211_ATTR_VENDOR_ID, 0x000ce7);
			nla_put_u32(m, NL80211_ATTR_VENDOR_SUBCMD, 0xA0D1);
			nla_put(m, NL80211_ATTR_VENDOR_DATA, n + 5, vb);
		} else {
		genlmsg_put(m, 0, 0, fam, 0, 0, NL80211_CMD_FRAME, 0);
		nla_put_u32(m, NL80211_ATTR_IFINDEX, ifidx);
		if (freq) nla_put_u32(m, NL80211_ATTR_WIPHY_FREQ, freq);
		if (!nowait) nla_put_flag(m, NL80211_ATTR_OFFCHANNEL_TX_OK);
		nla_put(m, NL80211_ATTR_FRAME, n, f);
		}
		want_cookie = 0; got_status = 0; acked = 0;
		int err = run(s, m);
		nlmsg_free(m);
		printf("frame %d: send err=%d (%s) cookie=%llx\n", i, err, err ? strerror(-err) : "ok", want_cookie);
		for (int w = 0; w < 50 && !got_status; w++) { nl_recvmsgs(ev, ecb); usleep(10000); }
		if (got_status) { nstat++; nack += acked; } else printf("  no tx_status\n");
		usleep(100000);
	}
	printf("summary: sent=%d status=%d acked=%d\n", count, nstat, nack);
	return 0;
}

static int do_rx(int argc, char **argv) {
	if (argc < 4) return 2;
	int ifidx = if_nametoindex(argv[2]);
	int secs = atoi(argv[3]);
	struct nl_sock *s = open_sock();
	static const unsigned char match[] = {0x7f, 0x00, 0x17, 0xf2};
	struct nl_msg *m = nlmsg_alloc();
	genlmsg_put(m, 0, 0, fam, 0, 0, NL80211_CMD_REGISTER_FRAME, 0);
	nla_put_u32(m, NL80211_ATTR_IFINDEX, ifidx);
	nla_put_u16(m, NL80211_ATTR_FRAME_TYPE, 0x00d0);
	if (getenv("NOMATCH")) nla_put(m, NL80211_ATTR_FRAME_MATCH, 0, match); else nla_put(m, NL80211_ATTR_FRAME_MATCH, sizeof(match), match);
	int err = run(s, m);
	nlmsg_free(m);
	printf("register_frame err=%d (%s)\n", err, err ? strerror(-err) : "ok");
	if (err) return 1;
	nl_socket_disable_seq_check(s);
	struct nl_cb *cb = nl_cb_alloc(NL_CB_DEFAULT);
	nl_cb_set(cb, NL_CB_VALID, NL_CB_CUSTOM, frame_cmd_cb, NULL);
	nl_socket_set_nonblocking(s);
	time_t end = time(NULL) + secs;
	while (time(NULL) < end) { nl_recvmsgs(s, cb); usleep(20000); }
	printf("nlmsgs=%d\n", nmsgs);
	return 0;
}


static int do_roc(int argc, char **argv) {
	if (argc < 5) return 2;
	int ifidx = if_nametoindex(argv[2]);
	int freq = atoi(argv[3]), ms = atoi(argv[4]);
	int reps = argc > 5 ? atoi(argv[5]) : 1;
	struct nl_sock *s = open_sock();
	for (int i = 0; i < reps; i++) {
		struct nl_msg *m = nlmsg_alloc();
		genlmsg_put(m, 0, 0, fam, 0, 0, NL80211_CMD_REMAIN_ON_CHANNEL, 0);
		nla_put_u32(m, NL80211_ATTR_IFINDEX, ifidx);
		nla_put_u32(m, NL80211_ATTR_WIPHY_FREQ, freq);
		nla_put_u32(m, NL80211_ATTR_DURATION, ms);
		int err = run(s, m);
		nlmsg_free(m);
		printf("roc %d: err=%d (%s)\n", i, err, err ? strerror(-err) : "ok");
		usleep(ms * 1000);
	}
	return 0;
}


static int do_ctl(int argc, char **argv) {
	if (argc < 4) return 2;
	int ifidx = if_nametoindex(argv[2]);
	unsigned freq = atoi(argv[3]);
	/* optional flags byte: bit0 keeps the P2P device BSS on freq */
	unsigned char vb[5] = {freq & 0xff, (freq >> 8) & 0xff, 0, 0,
			       argc > 4 ? atoi(argv[4]) : 0};
	int vlen = argc > 4 ? 5 : 4;
	struct nl_sock *s = open_sock();
	struct nl_msg *m = nlmsg_alloc();
	genlmsg_put(m, 0, 0, fam, 0, 0, NL80211_CMD_VENDOR, 0);
	nla_put_u32(m, NL80211_ATTR_IFINDEX, ifidx);
	nla_put_u32(m, NL80211_ATTR_VENDOR_ID, 0x000ce7);
	nla_put_u32(m, NL80211_ATTR_VENDOR_SUBCMD, 0xA0D2);
	nla_put(m, NL80211_ATTR_VENDOR_DATA, vlen, vb);
	int err = run(s, m);
	printf("awdl_ctl err=%d (%s)\n", err, err ? strerror(-err) : "ok");
	return err ? 1 : 0;
}

static int raw_sock(const char *ifn) {
	int fd = socket(AF_PACKET, SOCK_RAW, htons(ETH_P_ALL));
	struct sockaddr_ll sll = {0};
	sll.sll_family = AF_PACKET; sll.sll_protocol = htons(ETH_P_ALL); sll.sll_ifindex = if_nametoindex(ifn);
	if (fd < 0 || bind(fd, (struct sockaddr *)&sll, sizeof(sll))) { perror("raw socket"); exit(1); }
	return fd;
}

static int do_monrx(int argc, char **argv) {
	if (argc < 4) return 2;
	int fd = raw_sock(argv[2]);
	struct timeval tv = {1, 0};
	setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
	time_t end = time(NULL) + atoi(argv[3]);
	unsigned char b[4096]; int n, cnt = 0;
	while (time(NULL) < end) {
		n = recv(fd, b, sizeof(b), 0);
		if (n <= 0) continue;
		int rl = b[2] | (b[3] << 8);
		if (n < rl + 24) continue;
		unsigned char *f = b + rl;
		int freq = b[10] | (b[11] << 8);
		cnt++;
		if (cnt <= 6 || getenv("VERBOSE"))
			printf("mon freq=%d sig=%d len=%d fc=%02x DA=%02x:%02x:%02x:%02x:%02x:%02x SA=%02x:%02x:%02x:%02x:%02x:%02x body=%02x%02x%02x%02x %02x%02x%02x\n",
			       freq, (signed char)b[14], n - rl, f[0], f[4], f[5], f[6], f[7], f[8], f[9],
			       f[10], f[11], f[12], f[13], f[14], f[15], f[24], f[25], f[26], f[27], f[28], f[29], f[30]);
	}
	printf("monrx total=%d\n", cnt);
	return 0;
}

static int do_montx(int argc, char **argv) {
	if (argc < 6) return 2;
	int fd = raw_sock(argv[2]);
	unsigned char da[6], ta[6], b[300];
	if (parse_mac(argv[3], da) || parse_mac(argv[4], ta)) return 2;
	int count = atoi(argv[5]);
	for (int i = 0; i < count; i++) {
		memset(b, 0, 8); b[2] = 8;
		int n = build_awdl(b + 8, da, ta, i);
		int r = send(fd, b, n + 8, 0);
		printf("montx %d: %d\n", i, r);
		usleep(200000);
	}
	return 0;
}

int main(int argc, char **argv) {
	setvbuf(stdout, NULL, _IONBF, 0);
	if (argc >= 2 && !strcmp(argv[1], "tx")) return do_tx(argc, argv);
	if (argc >= 2 && !strcmp(argv[1], "rawtx")) { raw = 1; return do_tx(argc, argv); }
	if (argc >= 2 && !strcmp(argv[1], "rx")) return do_rx(argc, argv);
	if (argc >= 2 && !strcmp(argv[1], "roc")) return do_roc(argc, argv);
	if (argc >= 2 && !strcmp(argv[1], "ctl")) return do_ctl(argc, argv);
	if (argc >= 2 && !strcmp(argv[1], "monrx")) return do_monrx(argc, argv);
	if (argc >= 2 && !strcmp(argv[1], "montx")) return do_montx(argc, argv);
	fprintf(stderr, "usage: %s tx <if> <freq|0> <da> <ta> [count]\n       %s rx <if> <secs>\n", argv[0], argv[0]);
	return 2;
}
