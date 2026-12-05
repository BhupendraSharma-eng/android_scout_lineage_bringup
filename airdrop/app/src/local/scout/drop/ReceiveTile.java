package local.scout.drop;
import android.service.quicksettings.*; import android.os.SystemClock;
public final class ReceiveTile extends TileService {
 @Override public void onStartListening() { super.onStartListening(); Tile t=getQsTile(); if(t==null)return; boolean on=DropService.receiving; long left=Math.max(0,DropService.prefs(this).getLong("receive_until",0)-SystemClock.elapsedRealtime()); t.setState(on?Tile.STATE_ACTIVE:Tile.STATE_INACTIVE); t.setLabel("Scout Drop"); t.setSubtitle(on?"Everyone · "+((left+59999)/60000)+" min":"Everyone for 10 minutes"); t.updateTile(); }
 @Override public void onClick() { super.onClick(); DropService.command(this,DropService.receiving?DropService.RECEIVE_OFF:DropService.RECEIVE_ON); }
}
