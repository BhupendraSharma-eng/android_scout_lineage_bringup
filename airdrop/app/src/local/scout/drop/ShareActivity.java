package local.scout.drop;
import android.app.*; import android.os.*; import android.content.*; import android.net.Uri; import android.widget.*; import java.util.*; import org.json.*;
public final class ShareActivity extends Activity {
 private LinearLayout layout; private TextView status; private DropClient browse; private final ArrayList<Uri> uris=new ArrayList<>(); private String url; private boolean ble, sending;
 @Override public void onCreate(Bundle b) { super.onCreate(b); DropClient.init(this); layout=new LinearLayout(this); layout.setOrientation(1); layout.setPadding(24,24,24,24); setContentView(layout); status=new TextView(this); status.setText("Looking for devices…"); layout.addView(status);
 Intent i=getIntent(); if(Intent.ACTION_SEND_MULTIPLE.equals(i.getAction())) { ArrayList<Uri> u=i.getParcelableArrayListExtra(Intent.EXTRA_STREAM); if(u!=null)uris.addAll(u); } else { Uri u=i.getParcelableExtra(Intent.EXTRA_STREAM); if(u!=null)uris.add(u); else { String t=i.getStringExtra(Intent.EXTRA_TEXT); if(t!=null && (t.startsWith("https://")||t.startsWith("http://")))url=t; } }
 if(uris.isEmpty() && url==null) { status.setText("Share a file or HTTP link."); return; }
 if(!DropService.prefs(this).getBoolean("enabled",true)) { status.setText("Scout Drop is off."); return; }
 Conflicts.check(this,why->{if(why!=null){status.setText("Stopped: "+why);return;} Ble.start(this); ble=true; new Thread(()->{ DropClient.Result r=DropClient.run("start"); if(!r.ok()) { runOnUiThread(()->status.setText("Can't start: "+r.err)); return; } browse=DropClient.stream(new DropClient.Listener() { public void onEvent(JSONObject e) { if("found".equals(e.optString("event")))runOnUiThread(()->peer(e)); } public void onExit(int c,String err) { runOnUiThread(()->{if(!sending) status.setText(c==0?"Choose a device":"Browse failed: "+err);}); } },"browse","15"); }).start(); }); }
 private void peer(JSONObject e) { String target=e.optString("addr",e.optString("id")); String name=e.optString("name",target); if(target.isEmpty())return; Button b=new Button(this); b.setText(name); layout.addView(b); b.setOnClickListener(v->{ b.setEnabled(false); sending=true; status.setText("Preparing files…"); new Thread(()->send(target,name)).start(); }); }
 private void send(String target,String name) {
 Intent x=new Intent(this,DropService.class).setAction(DropService.SEND).putExtra(DropService.EXTRA_TARGET,target).putExtra(DropService.EXTRA_NAME,name).putParcelableArrayListExtra(DropService.EXTRA_FILES,uris).putExtra(DropService.EXTRA_URL,url).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
 if(!uris.isEmpty()){ android.content.ClipData clip=android.content.ClipData.newRawUri("files",uris.get(0)); for(int i=1;i<uris.size();i++)clip.addItem(new android.content.ClipData.Item(uris.get(i)));x.setClipData(clip); }
 startForegroundService(x); runOnUiThread(()->{status.setText("Sending to "+name);Button cancel=new Button(this);cancel.setText("Cancel");layout.addView(cancel);cancel.setOnClickListener(v->DropService.command(this,DropService.CANCEL_SEND));});
 }
 private final BroadcastReceiver updates=new BroadcastReceiver(){public void onReceive(Context c,Intent i){String p=i.getStringExtra("progress");if(p!=null)status.setText(p);}};
 @Override protected void onStart(){super.onStart();if(Build.VERSION.SDK_INT>=33)registerReceiver(updates,new IntentFilter(DropService.STATE_CHANGED),Context.RECEIVER_NOT_EXPORTED);else registerReceiver(updates,new IntentFilter(DropService.STATE_CHANGED));}
 @Override protected void onStop(){unregisterReceiver(updates);super.onStop();}
 @Override public void onDestroy() { if(browse!=null)browse.close(); if(ble)Ble.stop(); super.onDestroy(); }
}
