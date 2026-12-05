package local.scout.drop;
import android.app.*; import android.os.*; import android.content.*; import android.widget.*;

public final class MainActivity extends Activity {
    private TextView state, stats; private int taps;
    @Override public void onCreate(Bundle b) { super.onCreate(b); DropClient.init(this);
        java.util.ArrayList<String> missing=new java.util.ArrayList<>();
        for(String permission:new String[]{"android.permission.BLUETOOTH_ADVERTISE","android.permission.BLUETOOTH_CONNECT","android.permission.ACCESS_FINE_LOCATION","android.permission.NEARBY_WIFI_DEVICES","android.permission.POST_NOTIFICATIONS"}) if(checkSelfPermission(permission)!=android.content.pm.PackageManager.PERMISSION_GRANTED) missing.add(permission);
        if(!missing.isEmpty())requestPermissions(missing.toArray(new String[0]),1);
        LinearLayout l=new LinearLayout(this); l.setOrientation(1); l.setPadding(30,30,30,30); setContentView(l);
        Switch master=new Switch(this); master.setText("Scout Drop enabled"); master.setChecked(DropService.prefs(this).getBoolean("enabled",true)); l.addView(master);
        master.setOnCheckedChangeListener((v,on)-> { DropService.prefs(this).edit().putBoolean("enabled",on).apply(); if(!on) DropService.command(this,DropService.RECEIVE_OFF); });
        EditText name=new EditText(this); name.setSingleLine(); name.setHint("Device name"); name.setText(DropService.deviceName(this)); l.addView(name);
        name.setOnFocusChangeListener((v,focus)-> { if(!focus) DropService.prefs(this).edit().putString("name",name.getText().toString()).apply(); });
        Button alarms=new Button(this); alarms.setText("Allow alarms and reminders"); l.addView(alarms);
        alarms.setOnClickListener(v->{if(Build.VERSION.SDK_INT>=31)startActivity(new Intent(android.provider.Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, android.net.Uri.parse("package:"+getPackageName())));});
        Button receive=new Button(this); receive.setText("Everyone for 10 minutes"); l.addView(receive); receive.setOnClickListener(v->DropService.command(this,DropService.RECEIVE_ON));
        state=new TextView(this); l.addView(state); stats=new TextView(this); l.addView(stats);
        TextView version=new TextView(this); version.setText("Scout Drop 1.0"); version.setPadding(0,30,0,30); l.addView(version);
        version.setOnClickListener(v->{ if(++taps>=7) { taps=0; startActivity(new Intent(this,DeveloperActivity.class)); }});
    }
    @Override public void onResume() { super.onResume(); state.setText(DropService.status); new Thread(()-> { DropClient.Result r=DropClient.run("stats"); runOnUiThread(()->stats.setText(r.ok()?r.out:"Transfer statistics unavailable: "+r.err)); }).start(); }
}
