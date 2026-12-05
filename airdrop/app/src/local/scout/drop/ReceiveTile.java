package local.scout.drop;
import android.service.quicksettings.*; import android.os.*;
public final class ReceiveTile extends TileService {
 private final Handler handler=new Handler(Looper.getMainLooper()); private boolean listening;
 private final Runnable tick=new Runnable(){public void run(){if(!listening)return;update();handler.postDelayed(this,1000);}};
 private void update(){Tile t=getQsTile();if(t==null)return;long left=Math.max(0,DropService.prefs(this).getLong("receive_until",0)-SystemClock.elapsedRealtime());boolean on=DropService.prefs(this).getBoolean("receive",false)&&left>0;t.setState(on?Tile.STATE_ACTIVE:Tile.STATE_INACTIVE);t.setLabel("Scout Drop");t.setSubtitle(on?String.format(java.util.Locale.US,"Everyone · %d:%02d",left/60000,(left/1000)%60):"Everyone for 10 minutes");t.updateTile();}
 @Override public void onStartListening(){super.onStartListening();listening=true;tick.run();}
 @Override public void onStopListening(){listening=false;handler.removeCallbacks(tick);super.onStopListening();}
 @Override public void onClick(){super.onClick();DropService.command(this,DropService.prefs(this).getBoolean("receive",false)?DropService.RECEIVE_OFF:DropService.RECEIVE_ON);}
}
