package local.scout.drop;
import android.content.*;
import android.net.wifi.WifiManager;
import android.net.wifi.p2p.WifiP2pManager;
import android.provider.Settings;
final class Conflicts {
 interface Callback { void done(String reason); }
 static void check(Context c,Callback cb) {
  if(Settings.Global.getInt(c.getContentResolver(),Settings.Global.AIRPLANE_MODE_ON,0)!=0){cb.done("Airplane mode is on");return;}
  try { WifiManager w=c.getSystemService(WifiManager.class); int state=(Integer)WifiManager.class.getMethod("getWifiApState").invoke(w); if(state==13||state==12){cb.done("Hotspot is active");return;} } catch(Exception ignored){}
  java.util.concurrent.atomic.AtomicBoolean answered=new java.util.concurrent.atomic.AtomicBoolean();
  try { android.os.Handler handler=new android.os.Handler(c.getMainLooper()); handler.postDelayed(()->{if(answered.compareAndSet(false,true))cb.done("Unable to check Wi-Fi Direct");},3000); WifiP2pManager m=c.getSystemService(WifiP2pManager.class); if(m==null){if(answered.compareAndSet(false,true))cb.done(null);return;} WifiP2pManager.Channel ch=m.initialize(c,c.getMainLooper(),null); m.requestGroupInfo(ch,g->{if(answered.compareAndSet(false,true))cb.done(g!=null?"Wi-Fi Direct is active":null);}); } catch(Exception e){if(answered.compareAndSet(false,true))cb.done("Unable to check Wi-Fi Direct: "+e.getMessage());}
 }
}
