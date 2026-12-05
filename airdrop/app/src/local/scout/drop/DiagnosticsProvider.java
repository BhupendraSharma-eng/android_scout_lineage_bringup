package local.scout.drop;
import android.content.*; import android.database.Cursor; import android.net.Uri; import android.os.ParcelFileDescriptor; import java.io.*;
public final class DiagnosticsProvider extends ContentProvider {
 public boolean onCreate(){return true;}
 public String getType(Uri uri){return "application/zip";}
 public ParcelFileDescriptor openFile(Uri uri,String mode)throws FileNotFoundException{if(!"scoutdrop-diagnostics.zip".equals(uri.getLastPathSegment())||!"r".equals(mode))throw new FileNotFoundException();return ParcelFileDescriptor.open(new File(getContext().getCacheDir(),"diagnostics/scoutdrop-diagnostics.zip"),ParcelFileDescriptor.MODE_READ_ONLY);}
 public Cursor query(Uri u,String[] p,String s,String[] a,String o){return null;} public Uri insert(Uri u,ContentValues v){throw new UnsupportedOperationException();} public int delete(Uri u,String s,String[] a){throw new UnsupportedOperationException();} public int update(Uri u,ContentValues v,String s,String[] a){throw new UnsupportedOperationException();}
}
