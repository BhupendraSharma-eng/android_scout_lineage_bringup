package local.scout.drop;

import android.content.Context;
import android.net.LocalSocket;
import android.net.LocalSocketAddress;
import android.util.Log;
import java.io.*;
import java.nio.charset.StandardCharsets;
import org.json.*;

/** One command per connection. Socket events are JSON lines; hello v1 is mandatory. */
final class DropClient {
    static final String TAG = "ScoutDrop";
    interface Listener { void onEvent(JSONObject e); void onExit(int code, String error); }
    static final class Result {
        final int code; final String out, err;
        Result(int c, String o, String e) { code=c; out=o; err=e; }
        boolean ok() { return code==0; }
    }
    private static Context context;
    private LocalSocket socket;
    private Owly legacy;
    private volatile boolean closed;
    static void init(Context c) { context=c.getApplicationContext(); }
    static boolean debug() { return context != null && DropService.prefs(context).getBoolean("debug_transport", false); }
    static void property(boolean on) throws Exception {
        Class<?> c=Class.forName("android.os.SystemProperties");
        c.getMethod("set", String.class, String.class).invoke(null, "vendor.scoutdrop.run", on ? "1" : "0");
    }
    static Result run(String... args) {
        if (debug()) { Owly.Result r=Owly.run(args); return new Result(r.code,r.out,r.err); }
        try {
            if ("start".equals(args[0])) property(true);
            if ("stop".equals(args[0])) { property(false); return new Result(0,"",""); }
            // Synchronous callers must never wait indefinitely for a daemon response.
            LocalSocket s=connect(); s.setSoTimeout(5000);
            BufferedReader in=new BufferedReader(new InputStreamReader(s.getInputStream(),StandardCharsets.UTF_8));
            hello(in); write(s, command(args)); String line=in.readLine(); s.close();
            if (line==null) throw new IOException("daemon closed connection");
            JSONObject e=new JSONObject(line);
            return new Result("error".equals(e.optString("event")) ? 1 : 0,line,e.optString("message"));
        } catch (Exception e) { return new Result(-1,"",e.toString()); }
    }
    static DropClient stream(Listener listener, String... args) {
        DropClient d=new DropClient();
        if (debug()) {
            d.legacy=Owly.stream(new Owly.Listener() {
                public void onEvent(JSONObject e) { listener.onEvent(e); }
                public void onExit(int c,String e) { listener.onExit(c,e); }
            },args);
            return d;
        }
        new Thread(() -> {
            int attempts=0;
            while (!d.closed) {
                try {
                    d.socket=connect();
                    BufferedReader in=new BufferedReader(new InputStreamReader(d.socket.getInputStream(),StandardCharsets.UTF_8));
                    hello(in); write(d.socket, command(args)); attempts=0;
                    String line;
                    while (!d.closed && (line=in.readLine())!=null) {
                        JSONObject e=new JSONObject(line); listener.onEvent(e);
                        String event=e.optString("event");
                        if ("done".equals(event) || "result".equals(event) || "error".equals(event)) {
                            d.close(); listener.onExit("error".equals(event) ? 1 : 0,e.optString("message")); return;
                        }
                    }
                    if (!"receive".equals(args[0])) throw new IOException("daemon disconnected");
                } catch (Exception e) {
                    if (d.closed) return;
                    if (!"receive".equals(args[0]) || ++attempts>3) { listener.onExit(-1,e.toString()); return; }
                } finally { if (d.socket!=null) try { d.socket.close(); } catch(Exception ignored) {} }
                try { Thread.sleep(2000); } catch (InterruptedException e) { return; }
            }
        },"scoutdrop-"+args[0]).start();
        return d;
    }
    void send(String line) {
        if (legacy!=null) { legacy.send(line); return; }
        new Thread(() -> { try { if (socket!=null) write(socket,new JSONObject().put("cmd",line)); } catch(Exception e) { Log.w(TAG,"send",e); } }).start();
    }
    void close() { closed=true; if (legacy!=null) legacy.close(); if(socket!=null) try { socket.close(); } catch(Exception ignored) {} }
    private static LocalSocket connect() throws Exception {
        Exception last=null;
        for(int i=0;i<20;i++) { try { LocalSocket s=new LocalSocket(); s.connect(new LocalSocketAddress("/dev/socket/scoutdrop",LocalSocketAddress.Namespace.FILESYSTEM)); return s; } catch(Exception e) { last=e; Thread.sleep(250); } }
        throw last;
    }
    private static void hello(BufferedReader in) throws Exception { JSONObject h=new JSONObject(in.readLine()); if(!"hello".equals(h.optString("event")) || h.optInt("v")!=1) throw new IOException("unsupported daemon protocol"); }
    private static synchronized void write(LocalSocket s, JSONObject o) throws Exception { s.getOutputStream().write((o.toString()+"\n").getBytes(StandardCharsets.UTF_8)); s.getOutputStream().flush(); }
    private static JSONObject command(String... a) throws Exception {
        JSONObject o=new JSONObject().put("cmd",a[0]);
        switch(a[0]) {
            case "receive": if(a.length>1)o.put("name",a[1]); break;
            case "browse": if(a.length>1)o.put("seconds",Integer.parseInt(a[1])); break;
            case "send": o.put("target",a[1]); JSONArray f=new JSONArray(); for(int i=2;i<a.length;i++) f.put(a[i]); o.put("files",f); break;
            case "sendurl": o.put("target",a[1]).put("url",a[2]); break;
            case "get": o.put("key",a[1]); break;
            case "set": o.put("key",a[1]).put("value",a[2]); if(a.length>3)o.put("persist",true); break;
        }
        return o;
    }
}
