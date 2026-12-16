package bi.hafi.nativepreview;

import android.graphics.*;
import android.content.Context;
import android.view.*;
import android.widget.*;
import java.util.UUID;

final class MediaService {
    static String save(Context context,Bitmap image)throws java.io.IOException {
        String file=UUID.randomUUID()+".jpg";
        try(java.io.FileOutputStream out=context.openFileOutput(file,Context.MODE_PRIVATE)){
            if(!image.compress(Bitmap.CompressFormat.JPEG,80,out))throw new java.io.IOException();
        }
        return file;
    }
    static Bitmap read(Context context,String file,int sample) {
        if(file.isEmpty() || file.contains("/"))return null;
        if(!file.startsWith("seed-")){
            BitmapFactory.Options opt=new BitmapFactory.Options();opt.inSampleSize=sample;
            return BitmapFactory.decodeFile(context.getFileStreamPath(file).getPath(),opt);
        }
        boolean wide=file.endsWith("landscape");
        Bitmap bitmap=Bitmap.createBitmap(wide?900:300,300,Bitmap.Config.ARGB_8888);
        Canvas c=new Canvas(bitmap);Paint p=new Paint(Paint.ANTI_ALIAS_FLAG);
        if(wide){
            c.drawColor(0xff9ee1d3);p.setColor(0xffffdf94);c.drawCircle(file.contains("user")?678:238,94,58,p);
            p.setColor(0xff57b5a1);c.drawOval(-230,75,580,535,p);
            p.setColor(0xff228977);c.drawOval(180,104,1280,694,p);
            p.setColor(0xff086154);c.drawOval(-170,156,570,476,p);
            p.setColor(0xff094943);c.drawOval(344,215,1234,555,p);
        }else if(file.equals("seed-store")){
            c.drawColor(0xff066757);p.setColor(Color.WHITE);c.drawRoundRect(65,116,235,226,10,10,p);
            p.setColor(0xff066757);c.drawRect(90,155,135,226,p);c.drawRect(154,155,214,193,p);
            for(int i=0;i<5;i++){
                p.setColor(i%2==0?0xffffdf94:Color.WHITE);
                c.drawRoundRect(50+i*40,72,90+i*40,132,12,12,p);
            }
        }else{
            c.drawColor(0xffffd890);p.setColor(0xff2d2026);c.drawCircle(150,110,76,p);
            p.setColor(0xff07594f);c.drawCircle(150,327,128,p);
            p.setColor(0xff7c3e2e);c.drawRect(121,143,179,226,p);
            p.setColor(0xff98523b);c.drawOval(85,71,215,192,p);
            p.setColor(0xff2d2026);c.drawOval(94,49,199,96,p);c.drawCircle(124,124,5,p);c.drawCircle(179,124,5,p);
            p.setColor(Color.WHITE);c.drawOval(133,150,169,165,p);
            p.setColor(0xff98523b);c.drawOval(128,142,174,155,p);
        }
        return bitmap;
    }
    static View avatar(MainActivity a,String name,String initials,int size){
        Bitmap photo=read(a,name,2);
        if(photo==null){
            TextView label=a.pill(initials,a.WHITE,a.GREEN,0,size,size/3);
            label.setBackground(a.bg(a.GREEN,size,0));return label;
        }
        ImageView v=new ImageView(a);v.setScaleType(ImageView.ScaleType.CENTER_CROP);
        v.setImageBitmap(photo);v.setBackground(a.bg(a.WHITE,size,0));v.setClipToOutline(true);return v;
    }
    static android.app.AlertDialog crop(MainActivity a,Bitmap source,int type){
        boolean wide=type==1;
        LinearLayout body=a.row(true);a.pad(body,18,12);
        ScrollView scroll=new ScrollView(a);scroll.addView(body);
        ImageView preview=new ImageView(a);preview.setAdjustViewBounds(true);body.addView(preview,-1,-2);
        SeekBar[] bars=new SeekBar[3];
        for(int j=0;j<3;j++){
            String title=new String[]{"Zoom","Horizontal","Vertical"}[j];
            bars[j]=new SeekBar(a);bars[j].setMax(100);bars[j].setProgress(j==0?0:50);
            bars[j].setContentDescription(title);
            a.add(body,a.txt(title,14,Color.DKGRAY,false),10);a.add(body,bars[j],6);
        }
        Bitmap result=Bitmap.createBitmap(wide?1200:512,wide?400:512,Bitmap.Config.ARGB_8888);
        Runnable update=()->{
            float w=result.getWidth(),h=result.getHeight();
            float scale=Math.max(w/source.getWidth(),h/source.getHeight())*(1+bars[0].getProgress()/50f);
            float iw=source.getWidth()*scale,ih=source.getHeight()*scale;
            float x=(w-iw)*bars[1].getProgress()/100f,y=(h-ih)*bars[2].getProgress()/100f;
            new Canvas(result).drawBitmap(source,null,new RectF(x,y,x+iw,y+ih),new Paint(Paint.FILTER_BITMAP_FLAG));
            preview.setImageBitmap(result);
        };
        update.run();
        for(SeekBar bar:bars)bar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener(){
            public void onStartTrackingTouch(SeekBar s){}
            public void onStopTrackingTouch(SeekBar s){}
            public void onProgressChanged(SeekBar s,int progress,boolean user){update.run();}
        });
        return new android.app.AlertDialog.Builder(a).setTitle(wide?"Crop banner":"Crop square").setView(scroll)
            .setNegativeButton("Cancel",null).setPositiveButton("Use photo",(d,n)->{
                try{a.extra.put("result",save(a,result));a.apply("profileImage",type);}
                catch(Exception e){a.notice("Could not save image.");}
            }).show();
    }
}
