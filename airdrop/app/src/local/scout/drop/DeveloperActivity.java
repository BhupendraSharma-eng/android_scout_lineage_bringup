package local.scout.drop;
import android.app.*; import android.os.*; import android.content.*; import android.widget.*;
public final class DeveloperActivity extends Activity {
 @Override public void onCreate(Bundle b) { super.onCreate(b); DropClient.init(this); LinearLayout l=new LinearLayout(this); l.setPadding(24,24,24,24); l.setOrientation(1); setContentView(l);
 Switch transport=new Switch(this); transport.setText("Root debug transport (legacy owly_ctl.sh)"); transport.setChecked(DropClient.debug()); l.addView(transport); transport.setOnCheckedChangeListener((v,on)->DropService.prefs(this).edit().putBoolean("debug_transport",on).apply());
 EditText key=new EditText(this); key.setHint("Key: mode, standalone_freq, flags, tx_rate, tx_air_ahead_us"); l.addView(key); EditText value=new EditText(this); value.setHint("Value"); l.addView(value); TextView result=new TextView(this); l.addView(result);
 Button get=new Button(this); get.setText("Get"); l.addView(get); get.setOnClickListener(v->command(result,"get",key.getText().toString())); Button set=new Button(this); set.setText("Set"); l.addView(set); set.setOnClickListener(v->command(result,"set",key.getText().toString(),value.getText().toString()));
 Button stats=new Button(this); stats.setText("Stats"); l.addView(stats); stats.setOnClickListener(v->command(result,"stats")); }
 private void command(TextView view,String... args) { new Thread(()->{ DropClient.Result r=DropClient.run(args); runOnUiThread(()->view.setText(r.ok()?r.out:r.err)); }).start(); }
}
