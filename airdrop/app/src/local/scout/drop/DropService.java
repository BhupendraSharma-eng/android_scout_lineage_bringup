package local.scout.drop;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.service.quicksettings.TileService;
import android.util.Log;
import java.util.ArrayList;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Owns the radio and the owly processes: the receiver while "receive" is
 * on, and one send at a time. Everything the user sees outside the app is
 * a notification from here.
 */
public final class DropService extends Service {
    static final String RECEIVE_ON = "local.scout.drop.RECEIVE_ON";
    static final String RECEIVE_OFF = "local.scout.drop.RECEIVE_OFF";
    static final String SEND = "local.scout.drop.SEND";
    static final String CANCEL_SEND = "local.scout.drop.CANCEL_SEND";
    static final String ACCEPT = "local.scout.drop.ACCEPT";
    static final String DECLINE = "local.scout.drop.DECLINE";
    static final String STATE_CHANGED = "local.scout.drop.STATE";

    static final String EXTRA_TARGET = "target", EXTRA_NAME = "name",
        EXTRA_FILES = "files", EXTRA_URL = "url";

    private static final String CH_STATUS = "status", CH_ASK = "ask", CH_DONE = "done";
    private static final int ID_FG = 1, ID_ASK = 2, ID_SEND = 3;
    private static int nextId = 100;

    /** What the UI shows; written from the service only. */
    static volatile String status = "Off";
    static volatile boolean receiving;

    private final Handler main = new Handler(Looper.getMainLooper());
    private NotificationManager nm;
    private DropClient receiver, sender;
    private int failures;
    private final android.content.BroadcastReceiver coexist = new android.content.BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            String a=i.getAction(); String why=null;
            if (Intent.ACTION_AIRPLANE_MODE_CHANGED.equals(a) && i.getBooleanExtra("state",false)) why="Airplane mode is on";
            if ("android.net.wifi.WIFI_AP_STATE_CHANGED".equals(a) && i.getIntExtra("wifi_state",0)==13) why="Hotspot is active";
            if (android.net.wifi.p2p.WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION.equals(a)) {
                android.net.NetworkInfo n=i.getParcelableExtra(android.net.wifi.p2p.WifiP2pManager.EXTRA_NETWORK_INFO);
                if(n!=null && n.isConnected()) why="Wi-Fi Direct is active";
            }
            if(why!=null) { prefs(c).edit().putBoolean("receive",false).apply(); stopReceiver(); new Thread(()->DropClient.run("cancel")).start(); setStatus("Stopped: "+why); }
        }
    };

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("drop", MODE_PRIVATE);
    }

    static String deviceName(Context c) {
        return prefs(c).getString("name", "Scout");
    }

    static void command(Context c, String action) {
        c.startForegroundService(new Intent(c, DropService.class).setAction(action));
    }

    @Override public void onCreate() {
        super.onCreate();
        DropClient.init(this);
        android.content.IntentFilter filter=new android.content.IntentFilter();
        filter.addAction(Intent.ACTION_AIRPLANE_MODE_CHANGED);
        filter.addAction("android.net.wifi.WIFI_AP_STATE_CHANGED");
        filter.addAction(android.net.wifi.p2p.WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION);
        if (android.os.Build.VERSION.SDK_INT >= 33) registerReceiver(coexist,filter,Context.RECEIVER_EXPORTED);
        else registerReceiver(coexist,filter);
        nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel(CH_STATUS, "AirDrop status", NotificationManager.IMPORTANCE_LOW));
        NotificationChannel ask = new NotificationChannel(CH_ASK, "Incoming AirDrop", NotificationManager.IMPORTANCE_HIGH);
        ask.enableVibration(true);
        nm.createNotificationChannel(ask);
        nm.createNotificationChannel(new NotificationChannel(CH_DONE, "Finished transfers", NotificationManager.IMPORTANCE_DEFAULT));
    }

    @Override public void onDestroy() { unregisterReceiver(coexist); main.removeCallbacks(expire); super.onDestroy(); }

    @Override public IBinder onBind(Intent i) { return null; }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        foreground();
        if(intent==null){stopSelf();return START_NOT_STICKY;}
        String action = intent.getAction();
        if (action == null) action = RECEIVE_ON;
        if ((RECEIVE_ON.equals(action) || SEND.equals(action)) && !intent.getBooleanExtra("conflict_checked",false)) {
            Intent next=new Intent(intent).putExtra("conflict_checked",true);
            Conflicts.check(this,why->{if(why!=null){setStatus("Stopped: "+why);done("Scout Drop unavailable",why,null);stopIfIdle();}else onStartCommand(next,flags,startId);});
            return START_NOT_STICKY;
        }
        switch (action) {
            case RECEIVE_ON:
                if (!prefs(this).getBoolean("enabled", true)) { setStatus("Scout Drop is off"); stopSelf(); break; }
                if (android.os.Build.VERSION.SDK_INT >= 31 && !getSystemService(AlarmManager.class).canScheduleExactAlarms()) {
                    setStatus("Allow alarms and reminders in Scout Drop settings to receive");
                    done("Scout Drop needs alarm access", "Open Scout Drop to allow alarms and reminders", new Intent(this, MainActivity.class));
                    stopIfIdle();
                    break;
                }
                prefs(this).edit().putBoolean("receive", true).apply();
                failures = 0;
                long until = android.os.SystemClock.elapsedRealtime() + 600000;
                getSystemService(AlarmManager.class).setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP,until,self(RECEIVE_OFF));
                prefs(this).edit().putLong("receive_until", until).apply();
                main.removeCallbacks(expire); main.postDelayed(expire, 600000);
                Ble.start(this);
                startReceiver();
                break;
            case RECEIVE_OFF:
                prefs(this).edit().putBoolean("receive", false).apply();
                stopReceiver();
                break;
            case SEND:
                startSend(intent);
                break;
            case CANCEL_SEND:
                new Thread(() -> DropClient.run("cancel")).start();
                break;
            case ACCEPT:
            case DECLINE:
                nm.cancel(ID_ASK);
                if (receiver != null) receiver.send(ACCEPT.equals(action) ? "accept" : "decline");
                break;
        }
        return START_NOT_STICKY;
    }

    // ---- receive ---------------------------------------------------------

    private final Runnable expire = () -> { prefs(this).edit().putBoolean("receive", false).apply(); stopReceiver(); };

    private void startReceiver() {
        if (receiver != null) return;
        setStatus("Starting AWDL…");
        receiving = true;
        new Thread(() -> {
            DropClient.Result up = DropClient.run("start");
            main.post(() -> {
                if (!prefs(this).getBoolean("receive", false)) return;
                if (!up.ok()) {
                    receiving = false;
                    prefs(this).edit().putBoolean("receive", false).apply();
                    setStatus("Can't start: " + up.err);
                    stopIfIdle();
                    return;
                }
                receiver = DropClient.stream(new DropClient.Listener() {
                    @Override public void onEvent(JSONObject e) { main.post(() -> onReceiveEvent(e)); }
                    @Override public void onExit(int code, String err) { main.post(() -> onReceiverExit(code, err)); }
                }, "receive", deviceName(this));
            });
        }).start();
    }

    private void stopReceiver() {
        receiving = false;
        getSystemService(AlarmManager.class).cancel(self(RECEIVE_OFF));
        main.removeCallbacks(expire); Ble.stop();
        prefs(this).edit().putBoolean("receive",false).putLong("receive_until",0).apply();
        if (receiver != null) {
            receiver.close();
            receiver = null;
        }
        nm.cancel(ID_ASK);
        setStatus("Off");
        stopIfIdle();
    }

    private void onReceiverExit(int code, String err) {
        receiver = null;
        if (!prefs(this).getBoolean("receive", false)) return;
        // The radio went away (Wi-Fi roamed, owlyd restarted): try again a
        // few times before giving up.
        if (++failures <= 3) {
            setStatus("Restarting… (" + err + ")");
            main.postDelayed(this::startReceiver, 3000);
        } else {
            receiving = false;
            prefs(this).edit().putBoolean("receive", false).apply();
            setStatus("Stopped: " + err);
            stopIfIdle();
        }
    }

    private void onReceiveEvent(JSONObject e) {
        switch (e.optString("event")) {
            case "ready":
                failures = 0;
                setStatus("Visible as “" + e.optString("name") + "”");
                break;
            case "request":
                ask(e);
                break;
            case "accepted":
                nm.cancel(ID_ASK);
                setStatus("Receiving…");
                break;
            case "declined":
            case "withdrawn":
                nm.cancel(ID_ASK);
                setStatus("Visible as “" + deviceName(this) + "”");
                break;
            case "received":
                received(e);
                setStatus("Visible as “" + deviceName(this) + "”");
                break;
            case "urls":
                urls(e.optJSONArray("urls"));
                break;
            case "failed":
                done("Transfer failed", e.optString("reason"), null);
                setStatus("Visible as “" + deviceName(this) + "”");
                break;
        }
    }

    private void ask(JSONObject e) {
        String from = e.optString("from", "Someone");
        JSONObject offer = e.optJSONObject("offer");
        String what = "something";
        if (offer != null) {
            JSONArray files = offer.optJSONArray("files");
            JSONArray urls = offer.optJSONArray("urls");
            if (files != null && files.length() == 1) {
                JSONObject f = files.optJSONObject(0);
                what = "“" + f.optString("name") + "”" + size(f.optLong("size", -1));
            } else if (files != null) {
                long total = 0;
                for (int i = 0; i < files.length(); i++) total += Math.max(0, files.optJSONObject(i).optLong("size", 0));
                what = files.length() + " files" + size(total);
            } else if (urls != null && urls.length() > 0) {
                what = urls.optString(0);
            }
        }
        Notification n = new Notification.Builder(this, CH_ASK)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(from + " wants to AirDrop")
            .setContentText(what)
            .setStyle(new Notification.BigTextStyle().bigText(what))
            .setCategory(Notification.CATEGORY_CALL)
            .setTimeoutAfter(14000)
            .setAutoCancel(true)
            .addAction(new Notification.Action.Builder(null, "Decline", self(DECLINE)).build())
            .addAction(new Notification.Action.Builder(null, "Accept", self(ACCEPT)).build())
            .build();
        nm.notify(ID_ASK, n);
    }

    private void received(JSONObject event) {
        new Thread(() -> {
            JSONArray files=event.optJSONArray("files"), paths=event.optJSONArray("paths");
            String transfer=event.optString("transfer");
            ArrayList<Uri> pending=new ArrayList<>();
            try {
                int count=files!=null?files.length():(DropClient.debug() && paths!=null?paths.length():0);
                if(count==0) throw new java.io.IOException("Missing received files");
                for(int i=0;i<count;i++) {
                    JSONObject f=files!=null?files.getJSONObject(i):null;
                    String path=paths!=null?paths.optString(i):null;
                    String name=f!=null?f.optString("name","file"):new java.io.File(path).getName();
                    String mime=f!=null?f.optString("mime","application/octet-stream"):"application/octet-stream";
                    android.content.ContentValues values=new android.content.ContentValues();
                    values.put(android.provider.MediaStore.Downloads.DISPLAY_NAME,name);
                    values.put(android.provider.MediaStore.Downloads.MIME_TYPE,mime);
                    values.put(android.provider.MediaStore.Downloads.RELATIVE_PATH,"Download/AirDrop");
                    values.put(android.provider.MediaStore.Downloads.IS_PENDING,1);
                    Uri uri=getContentResolver().insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI,values);
                    if(uri==null)throw new java.io.IOException("MediaStore insert failed");
                    pending.add(uri);
                    if(f!=null) {
                        try(android.os.ParcelFileDescriptor out=getContentResolver().openFileDescriptor(uri,"w")) {
                            if(out==null)throw new java.io.IOException("MediaStore open failed");
                            DropClient.fetch(transfer,i,out);
                        }
                    } else {
                        // The legacy root script writes its own files outside the app's
                        // scoped-storage ownership. Read them through the selected su transport.
                        Process cat=new ProcessBuilder("su","-c","cat -- "+Owly.quote(path))
                            .redirectError(new java.io.File("/dev/null")).start();
                        try(java.io.OutputStream out=getContentResolver().openOutputStream(uri);
                            java.io.InputStream in=cat.getInputStream()) {
                            if(out==null)throw new java.io.IOException("MediaStore open failed");
                            byte[] buf=new byte[65536];int n;while((n=in.read(buf))!=-1)out.write(buf,0,n);
                            if(cat.waitFor()!=0)throw new java.io.IOException("Legacy file read failed");
                        } finally { cat.destroy(); }
                    }
                }
                for(Uri uri:pending){android.content.ContentValues v=new android.content.ContentValues();v.put(android.provider.MediaStore.Downloads.IS_PENDING,0);if(getContentResolver().update(uri,v,null,null)!=1)throw new java.io.IOException("MediaStore publish failed");}
                if(files!=null){DropClient.Result ack=DropClient.run("ack",transfer);if(!ack.ok())throw new java.io.IOException("ack failed: "+ack.err);}
                main.post(()->done("Files received","Saved to Download/AirDrop",null));
            } catch(Exception ex) {
                for(Uri uri:pending) getContentResolver().delete(uri,null,null);
                main.post(()->done("Couldn't save received file",ex.toString(),null));
            }
        }).start();
    }

    private void urls(JSONArray urls) {
        if (urls == null) return;
        for (int i = 0; i < urls.length(); i++) {
            String u = urls.optString(i);
            Intent open = new Intent(Intent.ACTION_VIEW, Uri.parse(u)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            // Never opened by itself (owly's SEC-4): the user taps it.
            done("Link received", u, open);
        }
    }

    // ---- send ------------------------------------------------------------

    private void startSend(Intent intent) {
        if (sender != null) {
            done("AirDrop busy", "Another send is still running", null);
            stopIfIdle();
            return;
        }
        final String target = intent.getStringExtra(EXTRA_TARGET);
        final String name = intent.getStringExtra(EXTRA_NAME);
        final ArrayList<Uri> files = intent.getParcelableArrayListExtra(EXTRA_FILES);
        final String url = intent.getStringExtra(EXTRA_URL);
        progress("Waiting for " + name + "…", -1, -1);
        Ble.start(this);
        new Thread(() -> {
            DropClient.Result up = DropClient.run("start");
            main.post(() -> {
                if (!up.ok()) { sendDone("Can't send", up.err); return; }
                List<String> args = new ArrayList<>();
                if (url != null) { args.add("sendurl"); args.add(target); args.add(url); }

                DropClient.Listener sendListener = new DropClient.Listener() {
                    String result;
                    @Override public void onEvent(JSONObject e) { main.post(() -> {
                        switch (e.optString("event")) {
                            case "asking": progress("Waiting for " + name + " to accept…", -1, -1); break;
                            case "accepted": progress("Sending to " + name + "…", 0, 1); break;
                            case "progress": progress("Sending to " + name + "…", e.optLong("sent"), e.optLong("total")); break;
                            case "result":
                                result = e.optString("result");
                                if ("failed".equals(result)) result += ": " + e.optString("reason");
                                break;
                        }
                    }); }
                    @Override public void onExit(int code, String err) { main.post(() -> {
                        if ("delivered".equals(result)) sendDone("Sent to " + name, null);
                        else if ("declined".equals(result)) sendDone(name + " declined", null);
                        else sendDone("Couldn't send to " + name, result != null ? result : err);
                    }); }
                };
                sender = url != null ? DropClient.stream(sendListener,args.toArray(new String[0])) : DropClient.sendFiles(sendListener,target,files);
            });
        }).start();
    }

    private void sendDone(String title, String text) {
        sender = null;
        Ble.stop();
        nm.cancel(ID_SEND);
        done(title, text, null);
        sendBroadcast(new Intent(STATE_CHANGED).setPackage(getPackageName()).putExtra("progress",title+(text==null?"":": "+text)));
        stopIfIdle();
    }

    private long lastProgress;

    private void progress(String title, long sent, long total) {
        long now = System.currentTimeMillis();
        if (sent >= 0 && sent < total && now - lastProgress < 400) return;
        lastProgress = now;
        Notification.Builder b = new Notification.Builder(this, CH_STATUS)
            .setSmallIcon(android.R.drawable.stat_sys_upload)
            .setContentTitle(title)
            .setOngoing(true)
            .addAction(new Notification.Action.Builder(null, "Cancel", self(CANCEL_SEND)).build());
        if (total > 0) {
            int pct = (int) (sent * 100 / total);
            b.setProgress(100, pct, false).setContentText(size(sent).trim() + " of " + size(total).trim());
        } else {
            b.setProgress(0, 0, true);
        }
        nm.notify(ID_SEND, b.build());
        sendBroadcast(new Intent(STATE_CHANGED).setPackage(getPackageName()).putExtra("progress",title+(total>0?" "+size(sent)+" /"+size(total):"")));
    }

    // ---- plumbing --------------------------------------------------------

    private void done(String title, String text, Intent open) {
        Notification.Builder b = new Notification.Builder(this, CH_DONE)
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle(title)
            .setAutoCancel(true);
        if (text != null && !text.isEmpty()) b.setContentText(text).setStyle(new Notification.BigTextStyle().bigText(text));
        if (open != null) b.setContentIntent(PendingIntent.getActivity(this, nextId, open,
            PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
        nm.notify(nextId++, b.build());
    }

    private PendingIntent self(String action) {
        return PendingIntent.getForegroundService(this, action.hashCode(),
            new Intent(this, DropService.class).setAction(action), PendingIntent.FLAG_IMMUTABLE);
    }

    private void foreground() {
        Intent open = new Intent(this, MainActivity.class);
        Notification n = new Notification.Builder(this, CH_STATUS)
            .setSmallIcon(android.R.drawable.ic_menu_share)
            .setContentTitle("AirDrop")
            .setContentText(status)
            .setOngoing(true)
            .setContentIntent(PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE))
            .addAction(new Notification.Action.Builder(null, "Turn off", self(RECEIVE_OFF)).build())
            .build();
        startForeground(ID_FG, n);
    }

    private void setStatus(String s) {
        status = s;
        Log.i(Owly.TAG, "status: " + s);
        if (receiving || sender != null) foreground();
        sendBroadcast(new Intent(STATE_CHANGED).setPackage(getPackageName()));
        try {
            TileService.requestListeningState(this, new ComponentName(this, ReceiveTile.class));
        } catch (Exception ignored) { }
    }

    private void stopIfIdle() {
        if (receiver == null && sender == null && !receiving) {
            sendBroadcast(new Intent(STATE_CHANGED).setPackage(getPackageName()));
            try {
                TileService.requestListeningState(this, new ComponentName(this, ReceiveTile.class));
            } catch (Exception ignored) { }
            // Nobody needs the radio: give the Wi-Fi back to itself.
            new Thread(() -> DropClient.run("stop")).start();
            stopForeground(STOP_FOREGROUND_REMOVE);
            stopSelf();
        }
    }

    static String size(long bytes) {
        if (bytes < 0) return "";
        if (bytes < 1024) return " " + bytes + " B";
        if (bytes < 1024 * 1024) return String.format(" %.0f KB", bytes / 1024.0);
        if (bytes < 1024L * 1024 * 1024) return String.format(" %.1f MB", bytes / 1048576.0);
        return String.format(" %.2f GB", bytes / 1073741824.0);
    }
}
