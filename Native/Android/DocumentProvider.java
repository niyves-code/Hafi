package bi.hafi.nativepreview;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import java.io.*;
import java.util.UUID;

// Read-only URI grants for the PDF specifically selected by the user.
public final class DocumentProvider extends ContentProvider {
    private static final String AUTHORITY="bi.hafi.nativepreview.documents";
    private static final long LIFETIME=24L*60*60*1000;
    private static File directory(Context context){return new File(context.getCacheDir(),"shared-documents");}
    static Uri prepare(Context context,String name,byte[] bytes) throws IOException{
        File dir=directory(context);
        if(!dir.isDirectory()&&!dir.mkdirs())throw new IOException();
        File[] old=dir.listFiles();
        if(old!=null)for(File file:old)if(System.currentTimeMillis()-file.lastModified()>LIFETIME)file.delete();
        String key=UUID.randomUUID().toString();
        try(FileOutputStream stream=new FileOutputStream(new File(dir,key))){stream.write(bytes);}
        return new Uri.Builder().scheme("content").authority(AUTHORITY).appendPath(key).appendPath(name).build();
    }
    private File resolve(Uri uri) throws FileNotFoundException{
        if(!AUTHORITY.equals(uri.getAuthority())||uri.getPathSegments().size()!=2)throw new FileNotFoundException();
        String key=uri.getPathSegments().get(0);
        if(!key.matches("[0-9a-f-]{36}"))throw new FileNotFoundException();
        File f=new File(directory(getContext()),key);
        if(!f.isFile()||System.currentTimeMillis()-f.lastModified()>LIFETIME)throw new FileNotFoundException();
        return f;
    }
    @Override public boolean onCreate(){return true;}
    @Override public String getType(Uri uri){return "application/pdf";}
    @Override public ParcelFileDescriptor openFile(Uri uri,String mode)throws FileNotFoundException {
        if(!"r".equals(mode))throw new FileNotFoundException();
        return ParcelFileDescriptor.open(resolve(uri),ParcelFileDescriptor.MODE_READ_ONLY);
    }
    @Override public Cursor query(Uri uri,String[] columns,String selection,String[] args,String order){
        if(columns==null)columns=new String[]{OpenableColumns.DISPLAY_NAME,OpenableColumns.SIZE};
        MatrixCursor result=new MatrixCursor(columns);
        try{
            File f=resolve(uri);
            MatrixCursor.RowBuilder row=result.newRow();
            for(String column:columns){
                if(OpenableColumns.DISPLAY_NAME.equals(column))row.add(uri.getLastPathSegment());
                else if(OpenableColumns.SIZE.equals(column))row.add(f.length());
                else row.add(null);
            }
        }catch(FileNotFoundException ignored){}
        return result;
    }
    @Override public Uri insert(Uri uri,ContentValues values){throw new UnsupportedOperationException();}
    @Override public int update(Uri uri,ContentValues values,String condition,String[] args){throw new UnsupportedOperationException();}
    @Override public int delete(Uri uri,String condition,String[] args){throw new UnsupportedOperationException();}
}
