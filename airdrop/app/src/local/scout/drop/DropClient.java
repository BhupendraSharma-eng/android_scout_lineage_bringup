package local.scout.drop;
import android.content.Context;
import android.net.*;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import android.database.Cursor;
import android.system.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.atomic.AtomicLong;
import org.json.*;

/** Contract v1 client. Each stream owns its socket and outgoing descriptors. */
final class DropClient {
 interface Listener { void onEvent(JSONObject e); void onExit(int code,String error); }
 static final class Result { final int code; final String out,err; Result(int c,String o,String e){code=c;out=o;err=e;} boolean ok(){return code==0;} }
 private static Context context;
 private static final AtomicLong ids=new AtomicLong();
 private volatile LocalSocket socket; private volatile Owly legacy; private volatile boolean closed;
 static void init(Context c){context=c.getApplicationContext();}
 static boolean debug(){return context!=null && DropService.prefs(context).getBoolean("debug_transport",false);}
 static void property(boolean on)throws Exception {Class.forName("android.os.SystemProperties").getMethod("set",String.class,String.class).invoke(null,"vendor.scoutdrop.run",on?"1":"0");}
 private static String line(InputStream in)throws IOException {ByteArrayOutputStream b=new ByteArrayOutputStream();int c;while((c=in.read())!=-1&&c!=10){if(b.size()>1048576)throw new IOException("line too long");b.write(c);}if(c==-1&&b.size()==0)throw new EOFException("daemon disconnected");return b.toString("UTF-8");}
 private static LocalSocket connect()throws Exception {Exception last=null;for(int i=0;i<20;i++){LocalSocket s=new LocalSocket();try{s.connect(new LocalSocketAddress("/dev/socket/scoutdrop",LocalSocketAddress.Namespace.FILESYSTEM));s.setSoTimeout(5000);JSONObject h=new JSONObject(line(s.getInputStream()));if(!"hello".equals(h.optString("event"))||h.optInt("v")!=1)throw new IOException("unsupported daemon protocol");return s;}catch(Exception e){try{s.close();}catch(Exception ignored){}last=e;Thread.sleep(250);}}throw last;}
 private static synchronized void write(LocalSocket s,JSONObject o,FileDescriptor[] fds)throws Exception {if(fds!=null)s.setFileDescriptorsForSend(fds);try{s.getOutputStream().write((o.toString()+"\n").getBytes(StandardCharsets.UTF_8));}finally{if(fds!=null)s.setFileDescriptorsForSend(null);}}
 private static JSONObject command(String... a)throws Exception {JSONObject o=new JSONObject().put("cmd",a[0]).put("id",ids.incrementAndGet());switch(a[0]){
 case "receive":o.put("name",a[1]);break; case "browse":o.put("seconds",Integer.parseInt(a[1]));break;
 case "sendurl":o.put("target",a[1]).put("url",a[2]);break;case "get":o.put("key",a[1]);break;
 case "set":Object v;try{v=new JSONTokener(a[2]).nextValue();}catch(Exception ex){v=a[2];}o.put("key",a[1]).put("value",v).put("persist",a.length>3&&Boolean.parseBoolean(a[3]));break;
 case "log":o.put("level",a[1]);break;case "fetch":o.put("transfer",a[1]).put("index",Integer.parseInt(a[2]));break;case "ack":o.put("transfer",a[1]);break;}return o;}
 static Result run(String... args){if(debug()){Owly.Result r=Owly.run(args);return new Result(r.code,r.out,r.err);}try{if("start".equals(args[0]))property(true);try(LocalSocket s=connect()){JSONObject cmd=command(args);write(s,cmd,null);JSONObject reply=new JSONObject(line(s.getInputStream()));if(!reply.has("id")||!cmd.get("id").toString().equals(reply.get("id").toString())||!reply.has("ok"))throw new IOException("invalid synchronous reply: "+reply);boolean ok=reply.getBoolean("ok");if("stop".equals(args[0]))property(false);return new Result(ok?0:1,reply.toString(),reply.optString("error"));}}catch(Exception e){if("stop".equals(args[0]))try{property(false);}catch(Exception ignored){}return new Result(-1,"",e.toString());}}
 static void fetch(String transfer,int index,OutputStream out)throws Exception {try(LocalSocket s=connect()){JSONObject cmd=command("fetch",transfer,Integer.toString(index));write(s,cmd,null);InputStream in=s.getInputStream();int first=in.read();if(first<0)throw new EOFException();FileDescriptor[] fds=s.getAncillaryFileDescriptors();JSONObject reply=new JSONObject(((char)first)+line(in));if(!"file".equals(reply.optString("event"))||!transfer.equals(reply.optString("transfer"))||index!=reply.optInt("index",-1)||fds==null||fds.length!=1){if(fds!=null)for(FileDescriptor fd:fds)try{Os.close(fd);}catch(Exception ignored){}throw new IOException("invalid fetch reply: "+reply);}try(InputStream file=new FileInputStream(fds[0])){copy(file,out);}}}
 private static void copy(InputStream in,OutputStream out)throws IOException {byte[] b=new byte[65536];int n;while((n=in.read(b))!=-1)out.write(b,0,n);}
 static DropClient stream(Listener listener,String... args){return start(listener,null,args);}
 static DropClient sendFiles(Listener listener,String target,ArrayList<Uri> uris){return start(listener,uris,"send",target);}
 private static DropClient start(Listener listener,ArrayList<Uri> uris,String... args){DropClient d=new DropClient();new Thread(()->{
 ArrayList<ParcelFileDescriptor> handles=new ArrayList<>();ArrayList<File> temporary=new ArrayList<>();
 try{JSONObject cmd=command(args);ArrayList<String> legacyArgs=new ArrayList<>(Arrays.asList(args));
 if(uris!=null){JSONArray files=new JSONArray();FileDescriptor[] fds=new FileDescriptor[uris.size()];for(int i=0;i<uris.size();i++){
 Uri u=uris.get(i);String name="file";try(Cursor c=context.getContentResolver().query(u,new String[]{OpenableColumns.DISPLAY_NAME},null,null,null)){if(c!=null&&c.moveToFirst()&&c.getString(0)!=null)name=c.getString(0);}
 ParcelFileDescriptor p=context.getContentResolver().openFileDescriptor(u,"r");if(p==null)throw new IOException("Cannot open "+u);handles.add(p);boolean regular=false;long size=0;
 try{StructStat st=Os.fstat(p.getFileDescriptor());regular=OsConstants.S_ISREG(st.st_mode);size=st.st_size;if(regular)Os.lseek(p.getFileDescriptor(),0,OsConstants.SEEK_SET);}catch(Exception ignored){regular=false;}
 if(!regular){File f=File.createTempFile("send-",".tmp",context.getCacheDir());temporary.add(f);try(InputStream in=new ParcelFileDescriptor.AutoCloseInputStream(p);OutputStream out=new FileOutputStream(f)){copy(in,out);}handles.remove(p);p=ParcelFileDescriptor.open(f,ParcelFileDescriptor.MODE_READ_ONLY);handles.add(p);size=f.length();}
 String mime=context.getContentResolver().getType(u);if(mime==null)mime="application/octet-stream";files.put(new JSONObject().put("name",name).put("size",size).put("mime",mime));fds[i]=p.getFileDescriptor();legacyArgs.add("/proc/"+android.os.Process.myPid()+"/fd/"+p.getFd());}
 cmd.put("target",args[1]).put("files",files);if(!debug()){d.socket=connect();write(d.socket,cmd,fds);}}
 if(debug()){java.util.concurrent.CountDownLatch done=new java.util.concurrent.CountDownLatch(1);d.legacy=Owly.stream(new Owly.Listener(){public void onEvent(JSONObject e){listener.onEvent(e);}public void onExit(int c,String err){listener.onExit(c,err);done.countDown();}},legacyArgs.toArray(new String[0]));if(d.legacy!=null)done.await();return;}
 int attempts=0;while(!d.closed){try{if(d.socket==null){d.socket=connect();write(d.socket,cmd,null);}d.socket.setSoTimeout(0);InputStream in=d.socket.getInputStream();while(!d.closed){JSONObject e=new JSONObject(line(in));if(e.has("ok")){if(!e.optBoolean("ok"))throw new IOException(e.optString("error"));continue;}listener.onEvent(e);String event=e.optString("event");if("done".equals(event)||"result".equals(event)||"failed".equals(event)||"error".equals(event)){listener.onExit(("failed".equals(event)||"error".equals(event))?1:0,e.optString("reason",e.optString("message")));return;}}}catch(Exception ex){if(d.closed)return;if(!"receive".equals(args[0])||++attempts>3)throw ex;}finally{if(d.socket!=null)try{d.socket.close();}catch(Exception ignored){}d.socket=null;}Thread.sleep(2000);}
 }catch(Exception e){if(!d.closed)listener.onExit(-1,e.toString());}finally{if(d.socket!=null)try{d.socket.close();}catch(Exception ignored){}for(ParcelFileDescriptor p:handles)try{p.close();}catch(Exception ignored){}for(File f:temporary)f.delete();}
 },"scoutdrop-"+args[0]).start();return d;}
 void send(String action){if(legacy!=null){legacy.send(action);return;}new Thread(()->{try{if(socket!=null)write(socket,command(action),null);}catch(Exception ignored){}}).start();}
 void close(){closed=true;if(legacy!=null)legacy.close();if(socket!=null)try{socket.close();}catch(Exception ignored){}}
}
