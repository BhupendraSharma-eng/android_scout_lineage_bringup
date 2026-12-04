package local.scout.drop;

import android.util.Log;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import org.json.JSONObject;

/** owly_ctl.sh run as root: JSON lines out, commands in. */
final class Owly {
    static final String TAG = "ScoutDrop";
    static final String CTL = "/data/local/tmp/owly_ctl.sh";

    interface Listener {
        void onEvent(JSONObject event);
        /** code is the exit status; err is the tail of stderr. */
        void onExit(int code, String err);
    }

    /** The result of a command run to the end. */
    static final class Result {
        final int code; final String out; final String err;
        Result(int code, String out, String err) { this.code = code; this.out = out; this.err = err; }
        boolean ok() { return code == 0; }
    }

    private final Process process;
    private final OutputStream stdin;

    private Owly(Process process) {
        this.process = process;
        this.stdin = process.getOutputStream();
    }

    static String quote(String s) { return "'" + s.replace("'", "'\\''") + "'"; }

    private static Process su(String... args) throws Exception {
        StringBuilder cmd = new StringBuilder("sh ").append(CTL);
        for (String a : args) cmd.append(' ').append(quote(a));
        return new ProcessBuilder("su", "-c", cmd.toString()).start();
    }

    /** Runs a ctl command to the end: start, stop, status. */
    static Result run(String... args) {
        try {
            Process p = su(args);
            p.getOutputStream().close();
            StringBuilder err = new StringBuilder();
            Thread t = drain(p, err);
            String out = readAll(p);
            int code = p.waitFor();
            t.join(1000);
            return new Result(code, out.trim(), err.toString().trim());
        } catch (Exception e) {
            return new Result(-1, "", "root isn't available: " + e.getMessage());
        }
    }

    /** Starts a streaming command: receive, browse, send. */
    static Owly stream(final Listener listener, String... args) {
        final Process p;
        try {
            p = su(args);
        } catch (Exception e) {
            listener.onExit(-1, "root isn't available: " + e.getMessage());
            return null;
        }
        final Owly owly = new Owly(p);
        final StringBuilder err = new StringBuilder();
        final Thread errs = drain(p, err);
        new Thread(() -> {
            try (BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream(), StandardCharsets.UTF_8))) {
                String line;
                while ((line = r.readLine()) != null) {
                    try {
                        listener.onEvent(new JSONObject(line));
                    } catch (Exception e) {
                        Log.w(TAG, "not JSON: " + line);
                    }
                }
            } catch (Exception e) {
                Log.w(TAG, "stdout", e);
            }
            int code;
            try { code = p.waitFor(); errs.join(1000); } catch (InterruptedException e) { code = -1; }
            listener.onExit(code, tail(err.toString()));
        }, "owly-" + args[0]).start();
        return owly;
    }

    /** One line to the process's stdin: accept or decline. */
    void send(String line) {
        new Thread(() -> {
            try {
                synchronized (stdin) {
                    stdin.write((line + "\n").getBytes(StandardCharsets.UTF_8));
                    stdin.flush();
                }
            } catch (Exception e) {
                Log.w(TAG, "stdin", e);
            }
        }).start();
    }

    /** Closing stdin ends a receiver; the rest are killed by ctl cancel. */
    void close() {
        try { stdin.close(); } catch (Exception ignored) { }
    }

    private static Thread drain(Process p, StringBuilder into) {
        Thread t = new Thread(() -> {
            try (BufferedReader r = new BufferedReader(new InputStreamReader(p.getErrorStream(), StandardCharsets.UTF_8))) {
                String line;
                while ((line = r.readLine()) != null) {
                    Log.i(TAG, "owly: " + line);
                    synchronized (into) {
                        into.append(line).append('\n');
                        if (into.length() > 8192) into.delete(0, into.length() - 4096);
                    }
                }
            } catch (Exception ignored) { }
        });
        t.start();
        return t;
    }

    private static String readAll(Process p) throws Exception {
        StringBuilder sb = new StringBuilder();
        try (BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream(), StandardCharsets.UTF_8))) {
            String line;
            while ((line = r.readLine()) != null) sb.append(line).append('\n');
        }
        return sb.toString();
    }

    private static String tail(String s) {
        String t = s.trim();
        int i = t.lastIndexOf('\n');
        return i < 0 ? t : t.substring(i + 1);
    }
}
