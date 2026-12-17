package bi.hafi.nativepreview;

import android.app.Activity;
import android.content.*;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.content.res.ColorStateList;
import android.os.Bundle;
import android.text.InputType;
import android.text.InputFilter;
import android.view.*;
import android.view.inputmethod.InputMethodManager;
import android.widget.*;
import org.json.*;
import static java.nio.charset.StandardCharsets.UTF_8;

public final class MainActivity extends Activity {
    static { System.loadLibrary("hafi"); }
    private static native byte[] update(byte[] previous, byte[] action, int index, byte[] field);
    final SettingsControls settings=new SettingsControls(this);
    boolean appliedDark;
    boolean darkMode(){
        int mode=view==null?0:view.optInt("theme");
        return mode==2 || (mode==0 && HafiNavigationBar.night(this));
    }
    void palette(){
        boolean dark=darkMode();
        GREEN=dark?0xff93e7ca:0xff0a453b;INK=dark?0xffedf7f1:0xff12312b;PAPER=dark?0xff101a17:0xfff6f7f1;
        LIME=dark?0xff133e33:0xffdef785;MINT=dark?0xff1c4137:0xffdeefe3;
        MUTED=dark?0xffb2c6bd:0xff516b60;WHITE=dark?0xff192823:0xffffffff;BORDER=dark?0xff35564b:0xffd6e1da;
    }
    int GREEN=0xff0a453b, INK=0xff12312b, PAPER=0xfff6f7f1, LIME=0xffdef785,
        MINT=0xffdeefe3, MUTED=0xff516b60, WHITE=0xffffffff, BORDER=0xffd6e1da;
    static final int MATCH=-1, WRAP=-2;
    JSONObject view,state;
    EditText field;
    ScrollView scroll;
    LinearLayout body;
    SharedPreferences marketStore;
    String saved;
    int dp(float v){return Math.round(v*getResources().getDisplayMetrics().density);}
    LinearLayout row(boolean vertical) {
        LinearLayout l=new LinearLayout(this);
        l.setOrientation(vertical ? LinearLayout.VERTICAL:LinearLayout.HORIZONTAL);
        l.setGravity(vertical ? Gravity.START:Gravity.CENTER_VERTICAL);
        return l;
    }
    void pad(View v,int h,int y){v.setPadding(dp(h),dp(y),dp(h),dp(y));}
    GradientDrawable bg(int color,int r,int border){
        GradientDrawable s=new GradientDrawable(); s.setColor(color); s.setCornerRadius(dp(r));
        if(border!=0) s.setStroke(dp(1),border);return s;
    }
    TextView txt(String s,float size,int color,boolean bold){
        TextView v=new TextView(this);v.setText(s);v.setTextColor(color);v.setTextSize(size);
        v.setTypeface(Typeface.create(bold?"sans-serif-medium":"sans-serif",Typeface.NORMAL));
        v.setGravity(Gravity.CENTER_VERTICAL); v.setIncludeFontPadding(true); return v;
    }
    void weight(LinearLayout parent,View child,int left){
        LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(0,WRAP,1);p.leftMargin=dp(left);parent.addView(child,p);
    }
    void add(LinearLayout parent, View child, int top){
        LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(MATCH,WRAP);p.topMargin=dp(top);parent.addView(child,p);
    }
    void bind(View v,String a,int n) {
        v.setForeground(new RippleDrawable(ColorStateList.valueOf(0x30128b70),null,bg(WHITE,22,0)));
        v.setFocusable(true);
        v.setOnClickListener(x->act(a,n));
    }
    TextView pill(String text,int fg,int fill,int border,int height,int size){
        TextView v=txt(text,size,fg,true);v.setGravity(Gravity.CENTER);v.setBackground(bg(fill,height>45?32:13,border));
        v.setMinHeight(dp(height));pad(v,4,3);return v;
    }
    @Override public void onCreate(Bundle b) {
        super.onCreate(b);
        if(marketStore==null)marketStore=getPreferences(MODE_PRIVATE);
        pendingLink=getIntent().getDataString();pendingNotice=getIntent().getStringExtra("notice");
        splash();
    }
    final java.util.Map<String,EditText> fields=new java.util.LinkedHashMap<>();
    byte[] pendingInvoice;
    private final java.util.concurrent.ExecutorService askWorker =
        java.util.concurrent.Executors.newSingleThreadExecutor();
    private Runnable pendingAsk;
    private java.util.concurrent.Future<?> activeAsk;
    private int askRevision;

    private void cancelAsk(){
        askRevision++;
        if(pendingAsk!=null)clock.removeCallbacks(pendingAsk);
        if(activeAsk!=null)activeAsk.cancel(true);
        pendingAsk=null;
        activeAsk=null;
    }

    private void watchAsk(EditText editor,String name){
        editor.addTextChangedListener(new android.text.TextWatcher(){
            public void beforeTextChanged(CharSequence text,int start,int count,int after){}
            public void onTextChanged(CharSequence text,int start,int before,int count){}
            public void afterTextChanged(android.text.Editable text){
                cancelAsk();
                if(!name.equals("askText")&&!name.equals("answer"))return;
                int version=askRevision;
                pendingAsk=()->previewAsk(editor,name,version);
                clock.postDelayed(pendingAsk,280);
            }
        });
    }

    private void previewAsk(EditText editor,String name,int version){
        if(version!=askRevision || fields.get(name)!=editor)return;
        String session=saved;
        JSONObject packet=new JSONObject();
        try{
            for(String key:fields.keySet())packet.put(key,fields.get(key).getText().toString());
        }catch(JSONException invalid){return;}
        activeAsk=askWorker.submit(()->{
            byte[] response=update(session.getBytes(UTF_8),"interpret".getBytes(UTF_8),0,packet.toString().getBytes(UTF_8));
            if(response==null || Thread.currentThread().isInterrupted())return;
            try{
                JSONObject preview=new JSONObject(new String(response,UTF_8));
                clock.post(()->{
                    if(version!=askRevision || saved!=session || fields.get(name)!=editor ||
                            isDestroyed() || isFinishing())return;
                    if(getCurrentFocus() instanceof EditText && getCurrentFocus()!=editor)return;
                    try{showAskPreview(editor,name,preview);}
                    catch(JSONException e){notice("Couldn’t suggest details. Edit your Ask to retry.");}
                });
            }catch(JSONException invalid){ /* Send always rechecks the latest fields. */ }
        });
    }

    // Keep the live input, IME composition and cursor attached. Only the rows below it change.
    private void showAskPreview(EditText editor,String name,JSONObject preview)throws JSONException{
        JSONArray blocks=preview.getJSONArray("blocks");
        int anchor=body.indexOfChild(editor);
        if(anchor<1 || !"core".equals(preview.optString("route")) ||
                !"ask".equals(preview.getJSONObject("state").optString("page")))return;
        for(int i=0;i<blocks.length();i++){
            JSONObject block=blocks.getJSONObject(i);
            if(!name.equals(block.optString("action")))continue;
            view=preview;
            saved=preview.getString("session");
            state=preview.getJSONObject("state");
            marketStore.edit().putString("market1",preview.getString("storage")).apply();
            String label=block.getString("title");
            ((TextView)body.getChildAt(anchor-1)).setText(label);
            editor.setContentDescription(label);
            body.removeViews(anchor+1,body.getChildCount()-anchor-1);
            fields.values().removeIf(field->field.getParent()!=body);
            if(errorView!=null)errorView.setVisibility(View.GONE);
            for(int j=i+1;j<blocks.length();j++)render(blocks.getJSONObject(j));
            return;
        }
    }

    void splash(){
        LinearLayout wrap=row(true);wrap.setGravity(Gravity.CENTER);
        wrap.setBackground(new GradientDrawable(GradientDrawable.Orientation.TL_BR,new int[]{0xff095949,0xff062929}));
        FrameLayout tile=new FrameLayout(this);
        wrap.addView(tile,dp(220),dp(220));
        for(int i=0;i<3;i++){
            View ring=new View(this);ring.setBackground(bg(0,50,MINT));
            tile.addView(ring,new FrameLayout.LayoutParams(dp(85),dp(85),Gravity.CENTER));
            ring.animate().setStartDelay(i*160).scaleX(2.5f).scaleY(2.5f).alpha(0).setDuration(1050).start();
        }
        TextView arrow=pill("➤",GREEN,LIME,0,88,50);
        arrow.setBackground(bg(LIME,50,0));arrow.setScaleX(.25f);arrow.setScaleY(.25f);arrow.setRotation(-220);
        tile.addView(arrow,new FrameLayout.LayoutParams(dp(88),dp(88),Gravity.CENTER));
        arrow.animate().scaleX(1).scaleY(1).rotation(-43).setDuration(760).setInterpolator(new android.view.animation.OvershootInterpolator()).start();
        TextView title=txt("hafi",51,WHITE,true);title.setAlpha(0);title.setTranslationY(-dp(20));
        wrap.addView(title);title.animate().alpha(1).translationY(-dp(46)).setStartDelay(300).setDuration(520).start();
        setContentView(wrap);
        configureWindow(false);
        wrap.postDelayed(()->{if(!isFinishing()&&!isDestroyed())act("start",0);},1700);
    }
    @Override public void onBackPressed(){
        if(view==null||view.optString("back").equals("exit"))super.onBackPressed();
        else act("back",0);
    }
    String derive(String login,String password) throws Exception {
        if(password.isEmpty())return "";
        String id=login.trim().toLowerCase(java.util.Locale.ROOT);
        if(!id.contains("@"))id=id.replaceAll("[^0-9]","");
        javax.crypto.spec.PBEKeySpec spec=new javax.crypto.spec.PBEKeySpec(password.toCharArray(),("hafi:"+id).getBytes(UTF_8),120000,256);
        byte[] bytes=javax.crypto.SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).getEncoded();
        spec.clearPassword();
        return android.util.Base64.encodeToString(bytes,android.util.Base64.NO_WRAP);
    }
    static final int NOTE=58;
    android.media.MediaRecorder recorder;
    android.media.MediaPlayer playing;
    String noteName;
    android.app.AlertDialog recording;
    void stopPlaying(){
        if(playing!=null){playing.release();playing=null;}
    }
    void finishNote(boolean send){
        if(recorder==null)return;
        boolean saved=false;
        try{recorder.stop();saved=true;}catch(RuntimeException e){if(send)notice("Record a longer note.");}
        recorder.release();recorder=null;
        if(recording!=null)recording.dismiss();
        if(send&&saved){extra.put("result",noteName);apply("voiceNote",0);}
        else deleteFile(noteName);
    }
    void recordNote(){
        stopPlaying();
        if(checkSelfPermission(android.Manifest.permission.RECORD_AUDIO)!=android.content.pm.PackageManager.PERMISSION_GRANTED){
            requestPermissions(new String[]{android.Manifest.permission.RECORD_AUDIO},NOTE);return;
        }
        try {
            noteName=java.util.UUID.randomUUID().toString()+".m4a";
            recorder=new android.media.MediaRecorder();
            recorder.setAudioSource(android.media.MediaRecorder.AudioSource.MIC);
            recorder.setOutputFormat(android.media.MediaRecorder.OutputFormat.MPEG_4);
            recorder.setAudioEncoder(android.media.MediaRecorder.AudioEncoder.AAC);
            recorder.setOutputFile(getFileStreamPath(noteName).getPath());
            recorder.prepare();recorder.start();
            recording=new android.app.AlertDialog.Builder(this).setTitle("Recording voice note")
                .setMessage("Up to 60 seconds. Tap Send to finish.")
                .setPositiveButton("Send",(d,n)->finishNote(true))
                .setNegativeButton("Discard",(d,n)->finishNote(false))
                .setOnCancelListener(d->finishNote(false)).show();
            final String active=noteName;
            scroll.postDelayed(()->{if(recorder!=null&&active.equals(noteName)){
                finishNote(false);notice("Recording limit reached. Try a shorter voice note.");
            }},60000);
        }catch(Exception e){finishNote(false);notice("Microphone unavailable. Type a message instead.");}
    }
    void playNote(int index){
        if(playing!=null){stopPlaying();return;}
        JSONArray blocks=view.optJSONArray("blocks");
        for(int i=0;i<blocks.length();i++){
            JSONObject block=blocks.optJSONObject(i);String kind=block.optString("kind");
            if(!kind.equals("chatTools")&&!kind.equals("audioFiles"))continue;
            String file=block.optJSONArray("items").optString(index);
            try {
                playing=new android.media.MediaPlayer();
                playing.setDataSource(getFileStreamPath(file).getPath());
                playing.setOnCompletionListener(p->stopPlaying());playing.prepare();playing.start();
            }catch(Exception e){stopPlaying();notice("Couldn’t play this note.");}
            return;
        }
    }
    @Override protected void onStop(){stopDictation();finishNote(false);stopPlaying();super.onStop();}
    static final int VOICE=51,CAMERA=52,LOCATION=53,IMAGE=54;
    final java.util.Map<String,String> extra=new java.util.HashMap<>();
    android.location.LocationListener fix;
    int language;
    void notice(String text){Toast.makeText(this,text,Toast.LENGTH_LONG).show();}
    private android.speech.SpeechRecognizer dictation;
    // Sellers dictate a listing offer in the editor. Buyers dictate an Ask.
    private String typed(){return view!=null && "editor".equals(view.optString("route"))?"the listing":"your Ask";}
    private void stopDictation(){
        if(dictation==null)return;
        android.speech.SpeechRecognizer current=dictation;
        dictation=null;
        current.destroy();
    }

    // An external recognizer can ignore EXTRA_PREFER_OFFLINE. Require the on-device engine.
    private void dictate(Intent request){
        if(android.os.Build.VERSION.SDK_INT<31 ||
                !android.speech.SpeechRecognizer.isOnDeviceRecognitionAvailable(this)){
            notice("Offline speech is unavailable. Type "+typed()+" instead.");
            return;
        }
        stopDictation();
        android.speech.SpeechRecognizer engine=android.speech.SpeechRecognizer.createOnDeviceSpeechRecognizer(this);
        dictation=engine;
        engine.setRecognitionListener(new android.speech.RecognitionListener(){
            public void onReadyForSpeech(Bundle params){if(dictation==engine)notice("Listening…");}
            public void onBeginningOfSpeech(){}
            public void onRmsChanged(float rms){}
            public void onBufferReceived(byte[] data){}
            public void onEndOfSpeech(){}
            public void onPartialResults(Bundle results){}
            public void onEvent(int type,Bundle params){}
            public void onError(int error){
                if(dictation!=engine)return;
                stopDictation();
                notice("Offline speech unavailable or unclear. Try another language or type "+typed()+".");
            }
            public void onResults(Bundle results){
                if(dictation!=engine)return;
                stopDictation();
                java.util.ArrayList<String> matches=results.getStringArrayList(android.speech.SpeechRecognizer.RESULTS_RECOGNITION);
                if(matches==null || matches.isEmpty()){notice("No speech detected. Please try again.");return;}
                extra.put("result",matches.get(0));
                apply("dictated",0);
            }
        });
        engine.startListening(request);
    }
    void capture(int code){
        String permission=code==VOICE?android.Manifest.permission.RECORD_AUDIO:code==CAMERA?android.Manifest.permission.CAMERA:android.Manifest.permission.ACCESS_COARSE_LOCATION;
        if(code!=IMAGE && checkSelfPermission(permission)!=android.content.pm.PackageManager.PERMISSION_GRANTED){
            requestPermissions(new String[]{permission},code);return;
        }
        try {
            if(code==LOCATION){locate();return;}
            Intent intent;
            if(code==VOICE){
                intent=new Intent(android.speech.RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
                intent.putExtra(android.speech.RecognizerIntent.EXTRA_PREFER_OFFLINE,true);
                intent.putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE_MODEL,android.speech.RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
                intent.putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE,new String[]{"en-US","fr-FR","sw-KE","rn-BI"}[language]);
                dictate(intent);
                return;
            } else if(code==CAMERA) intent=new Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE);
            else intent=new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*").putExtra(Intent.EXTRA_ALLOW_MULTIPLE,view.optString("route").equals("core"));
            startActivityForResult(intent,code);
        } catch(Exception e){notice(code==VOICE?"Speech unavailable. Type "+typed()+" instead.":code==LOCATION?"Location unavailable. Enter an address.":"Camera or photo picker unavailable. Choose another source.");}
    }
    @Override public void onRequestPermissionsResult(int code,String[] permissions,int[] results){
        super.onRequestPermissionsResult(code,permissions,results);
        if(code==97){notice(results.length>0 && results[0]==0?"Device alerts enabled.":"Notifications remain available in Hafi.");return;}
        if(code==NOTE){
            if(results.length>0&&results[0]==android.content.pm.PackageManager.PERMISSION_GRANTED)recordNote();
            else notice("Microphone denied. Enable access in Settings or type a message.");
            return;
        }
        if(results.length>0 && results[0]==android.content.pm.PackageManager.PERMISSION_GRANTED){capture(code);return;}
        notice(code==VOICE?"Microphone denied. Enable it in Settings or type "+typed()+".":code==CAMERA?"Camera denied. Choose a photo or enable Camera in Settings.":"Location denied. Type an address or enable Location in Settings.");
    }
    void stopLocation(){
        if(fix!=null){
            try{getSystemService(android.location.LocationManager.class).removeUpdates(fix);}catch(Exception ignored){}
            fix=null;
        }
    }
    @Override protected void onDestroy(){
        cancelAsk();
        askWorker.shutdownNow();
        stopLocation();
        super.onDestroy();
    }
    void locate(){
        stopLocation();
        android.location.LocationManager manager=getSystemService(android.location.LocationManager.class);
        String provider=manager.isProviderEnabled("fused")?"fused":manager.isProviderEnabled("network")?"network":"gps";
        if(!manager.isLocationEnabled()||!manager.isProviderEnabled(provider)){notice("Location unavailable. Type an address.");return;}
        fix=new android.location.LocationListener(){
            public void onLocationChanged(android.location.Location l){
                if(fix!=this)return;
                stopLocation();
                boolean asking="core".equals(view.optString("route")) && "ask".equals(state.optString("page"));
                extra.put("result",String.format(java.util.Locale.US,asking?"%.2f, %.2f":"%.4f, %.4f",l.getLatitude(),l.getLongitude()));
                apply("located",0);
            }
            public void onProviderEnabled(String p){}
            public void onProviderDisabled(String p){}
            public void onStatusChanged(String p,int s,Bundle b){}
        };
        notice("Finding your location…");
        final android.location.LocationListener request=fix;
        manager.requestSingleUpdate(provider,fix,getMainLooper());
        scroll.postDelayed(()->{if(fix==request){stopLocation();notice("Location unavailable. Type an address.");}},12000);
    }
    int pictureCount(){
        JSONArray blocks=view.optJSONArray("blocks");
        for(int i=0;i<blocks.length();i++){
            JSONObject b=blocks.optJSONObject(i);
            if("photos".equals(b.optString("kind")))return b.optJSONArray("items").length();
        }
        return 0;
    }
    void attach(android.net.Uri uri, Bitmap image)throws Exception {
        if(!view.optString("route").equals("chat") && pictureCount()>=(view.optString("route").equals("core")||view.optString("orderPage").equals("issue")?5:1)){notice("Photo limit reached.");return;}
        if(uri!=null) {
            ImageDecoder.Source source=ImageDecoder.createSource(getContentResolver(),uri);
            image=ImageDecoder.decodeBitmap(source,(decoder,info,src)->{
                int w=info.getSize().getWidth(),h=info.getSize().getHeight();
                float scale=Math.min(1f,1200f/Math.max(w,h));
                decoder.setTargetSize(Math.max(1,(int)(w*scale)),Math.max(1,(int)(h*scale)));
                decoder.setAllocator(ImageDecoder.ALLOCATOR_SOFTWARE);
            });
        }
        if(image==null)throw new java.io.IOException();
        if(view.optString("route").equals("profile")||view.optString("route").equals("shopProfile")){
            if(settings.cropType>=0)MediaService.crop(this,image,settings.cropType);
            settings.cropType=-1;return;
        }
        String file=MediaService.save(this,image);
        Bitmap sample=Bitmap.createScaledBitmap(image,12,12,true);
        int r=0,g=0,b=0;
        for(int x=0;x<12;x++)for(int y=0;y<12;y++){
            int pixel=sample.getPixel(x,y);
            r+=Color.red(pixel);g+=Color.green(pixel);b+=Color.blue(pixel);
        }
        extra.put("red",""+r/144);extra.put("green",""+g/144);extra.put("blue",""+b/144);
        if(uri!=null && (fields.containsKey("askText")||fields.containsKey("listingOffer"))){
            String column=android.provider.OpenableColumns.DISPLAY_NAME;
            try(android.database.Cursor cursor=getContentResolver().query(uri,new String[]{column},null,null,null)){
                if(cursor!=null && cursor.moveToFirst())extra.put("nameHint",cursor.getString(0));
            }catch(RuntimeException ignored){ /* Some pickers provide pixels only. */ }
        }
        extra.put("result",file);apply("attached",0);
    }
    void captureResult(int code,Intent data) {
        if(view==null||!view.optBoolean("signed"))return;
        try{
            if(code==CAMERA)attach(null,(Bitmap)data.getParcelableExtra("data"));
            else if(code==IMAGE){
                if(data.getClipData()==null)attach(data.getData(),null);
                else for(int i=0;i<data.getClipData().getItemCount();i++){
                    if(pictureCount()>=5){notice("Up to five photos per Ask.");break;}
                    attach(data.getClipData().getItemAt(i).getUri(),null);
                }
            }
        }catch(Exception e){notice("Couldn’t read that input. Please try again.");}
    }
    String pendingLink,pendingNotice;
    @Override protected void onNewIntent(Intent intent){
        super.onNewIntent(intent);
        pendingLink=intent.getDataString();pendingNotice=intent.getStringExtra("notice");
        verifyPending();
    }
    void verifyPending(){
        if(view==null || !view.optBoolean("signed") || view.optBoolean("progress"))return;
        if(pendingNotice!=null){
            extra.put("result",pendingNotice);pendingNotice=null;apply("noticeOrder",0);return;
        }
        if(pendingLink==null)return;
        String link=pendingLink;pendingLink=null;
        if(!link.matches("hafi://verify/[0-9a-fA-F-]{36}")){notice("Invalid document link.");return;}
        extra.put("result",link);apply("verifyLink",0);
    }
    void exportInvoice(String action) {
        JSONArray arr=view.optJSONArray("invoice");
        if(arr==null||arr.length()!=2)return;
        byte[] content=android.util.Base64.decode(arr.optString(1),android.util.Base64.NO_WRAP);
        String name=arr.optString(0);
        try{
            if(action.equals("pdf")){
                pendingInvoice=content;
                startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/pdf").putExtra(Intent.EXTRA_TITLE,name),42);
                return;
            }
            android.net.Uri uri=DocumentProvider.prepare(this,name,content);
            if(action.equals("sharePDF")){
                Intent send=new Intent(Intent.ACTION_SEND).setType("application/pdf").putExtra(Intent.EXTRA_STREAM,uri);
                send.setClipData(ClipData.newRawUri(name,uri));
                send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                startActivity(Intent.createChooser(send,name));
                return;
            }
            try(android.os.ParcelFileDescriptor fd=getContentResolver().openFileDescriptor(uri,"r");
                android.graphics.pdf.PdfRenderer renderer=new android.graphics.pdf.PdfRenderer(fd);
                android.graphics.pdf.PdfRenderer.Page page=renderer.openPage(0)){
                int width=Math.min(1560,getResources().getDisplayMetrics().widthPixels);
                int height=(int)((double)page.getHeight()/page.getWidth()*width);
                Bitmap bitmap=Bitmap.createBitmap(width,height,Bitmap.Config.ARGB_8888);
                bitmap.eraseColor(Color.WHITE);
                page.render(bitmap,null,null,android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY);
                ScrollView paper=new ScrollView(this);
                ImageView pageView=new ImageView(this);
                pageView.setImageBitmap(bitmap);pageView.setAdjustViewBounds(true);
                paper.addView(pageView,MATCH,WRAP);
                new android.app.AlertDialog.Builder(this).setView(paper).setPositiveButton("Done",null).show();
            }
        }catch(Exception e){notice("Could not open the document. Try downloading it.");}
    }
    void chooseDay(String action,int current){
        java.util.TimeZone utc=java.util.TimeZone.getTimeZone("UTC");
        java.util.Calendar day=java.util.Calendar.getInstance(utc);
        day.setTimeInMillis(current==0?System.currentTimeMillis()+7200000L:current*86400000L);
        android.app.DatePickerDialog pick=new android.app.DatePickerDialog(this,(picker,y,m,d)->{
            java.util.Calendar value=java.util.Calendar.getInstance(utc);
            value.clear();value.set(y,m,d);
            apply(action,(int)(value.getTimeInMillis()/86400000L));
        },day.get(java.util.Calendar.YEAR),day.get(java.util.Calendar.MONTH),day.get(java.util.Calendar.DAY_OF_MONTH));
        pick.setButton(android.content.DialogInterface.BUTTON_NEUTRAL,"Clear",(dialog,n)->apply(action,0));
        pick.show();
    }
    @Override protected void onActivityResult(int code,int result,Intent info){
        super.onActivityResult(code,result,info);
        if(code>=VOICE){
            if(result==RESULT_OK && info!=null)captureResult(code,info);
            return;
        }
        if(code!=42||result!=RESULT_OK||info==null||pendingInvoice==null)return;
        try(java.io.OutputStream out=getContentResolver().openOutputStream(info.getData())){
            out.write(pendingInvoice);notice("Invoice saved");
        }catch(Exception e){
            new android.app.AlertDialog.Builder(this).setMessage("Could not save PDF.")
                .setNegativeButton("Cancel",null).setPositiveButton("Try again",(d,n)->exportInvoice("pdf")).show();
        }
        finally{pendingInvoice=null;}
    }
    private final android.os.Handler clock=new android.os.Handler(android.os.Looper.getMainLooper());
    private final Runnable reconcileOrders=new Runnable(){
        public void run(){
            if(view!=null && java.util.Arrays.asList("queue","detail").contains(view.optString("orderPage")))apply("orderTick",0);
            clock.postDelayed(this,20000);
        }
    };
    @Override protected void onResume(){
        super.onResume();clock.post(reconcileOrders);
        if(settings.checking || view!=null && view.optString("route").equals("grace")){
            settings.checking=false;apply("refresh",0);
        }
    }
    @Override protected void onPause(){clock.removeCallbacks(reconcileOrders);super.onPause();}
    void publishOrders(JSONArray notices){
        if(notices==null || notices.length()==0)return;
        if(android.os.Build.VERSION.SDK_INT>=33 && checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS)!=0)return;
        android.app.NotificationManager manager=getSystemService(android.app.NotificationManager.class);
        manager.createNotificationChannel(new android.app.NotificationChannel("orders","Order updates",android.app.NotificationManager.IMPORTANCE_DEFAULT));
        for(int n=0;n<notices.length();n++){
            JSONObject notice=notices.optJSONObject(n);
            if(notice==null)continue;
            String id=notice.optString("id");
            Intent target=new Intent(this,MainActivity.class).putExtra("notice",id);
            android.app.PendingIntent open=android.app.PendingIntent.getActivity(this,id.hashCode(),target,
                android.app.PendingIntent.FLAG_UPDATE_CURRENT|android.app.PendingIntent.FLAG_IMMUTABLE);
            android.app.Notification notification=new android.app.Notification.Builder(this,"orders")
                .setSmallIcon(android.R.drawable.stat_notify_more).setContentTitle(notice.has("kind")?"Hafi · Stock":"Hafi · Order update")
                .setContentText(notice.optString("message")).setContentIntent(open).setAutoCancel(true).build();
            manager.notify((int)System.currentTimeMillis()+n,notification);
        }
    }
    void act(String key,int i) {
        if(view!=null && view.optBoolean("progress"))return;
        if(settings.intercept(key,i))return;
        if(key.equals("note")){recordNote();return;}
        if(key.equals("playVoice")){playNote(i);return;}
        if(key.equals("voice")){language=i;capture(VOICE);return;}
        if(key.equals("camera")){capture(CAMERA);return;}
        if(key.equals("image")){capture(IMAGE);return;}
        if(key.equals("locate")){capture(LOCATION);return;}
        if(key.equals("copy")){
            getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("Hafi",view.optString("message")));
            return;
        }
        if(key.equals("pdf")||key.equals("previewPDF")||key.equals("sharePDF")){exportInvoice(key);return;}
        if(key.equals("issue")||key.equals("credit")||key.equals("partialPayment")||key.equals("payInFull")){
            boolean credit=key.equals("credit"),issue=key.equals("issue");
            String msg=credit?"Cancel this document and reverse its full amount? Refunds are handled separately.":issue?"Issuing assigns a permanent number and locks the contents.":"Record this payment against the balance due?";
            if(issue){
                try{
                    String value=fields.get("withholding").getText().toString();
                    long tax=value.isEmpty()?0:Long.parseLong(value);
                    long balance=view.optLong("dueAmount")-tax;
                    if(tax<0||balance<0){notice("Check the withholding amount.");return;}
                    msg+="\nAmount due · "+String.format(java.util.Locale.US,"%,d",balance).replace(',',' ')+" FBu";
                }catch(Exception e){notice("Check the withholding amount.");return;}
            }
            new android.app.AlertDialog.Builder(this).setMessage(msg).setNegativeButton("Cancel",null)
                .setPositiveButton(credit?"Issue Credit Note":issue?"Issue":"Record payment",(d,n)->apply(key,i)).show();return;
        }
        if(key.equals("social")){Toast.makeText(this,"Social sign-in is coming soon",Toast.LENGTH_SHORT).show();return;}
        if(key.equals("enablePush")){
            if(android.os.Build.VERSION.SDK_INT>=33 && checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS)!=0)
                requestPermissions(new String[]{android.Manifest.permission.POST_NOTIFICATIONS},97);
            else notice("Device alerts enabled.");
            return;
        }
        if(java.util.Arrays.asList("remove","o.approve","o.cancel","o.decline","o.cash","o.confirm","o.dispute").contains(key)){
            String msg=key.equals("remove")?"Remove this listing?":key.equals("o.confirm")?"Confirm completion and release any held payment?":
                key.equals("o.cash")?"Confirm you received the cash in person?":key.equals("o.approve")?"Confirm a full refund? Return any cash in person.":key.equals("o.dispute")?"Send this dispute to Hafi support?":"Cancel the order and refund any held payment?";
            new android.app.AlertDialog.Builder(this).setMessage(msg)
                .setNegativeButton("Back",null).setPositiveButton("Confirm",(d,n)->apply(key,i)).show();return;
        }
        if(key.equals("authMode")){act(i==0?"signin":"signup",0);return;}
        apply(key,i);
    }
    void apply(String key,int i) {
        cancelAsk();
        stopDictation();
        stopLocation();
        int offset=scroll==null?0:scroll.getScrollY();
        if(getCurrentFocus()!=null)getSystemService(InputMethodManager.class).hideSoftInputFromWindow(getCurrentFocus().getWindowToken(),0);
        String old=view==null?"":view.optString("route")+state.optString("page")+view.optString("orderPage");
        try {
            if(key.equals("start"))saved=marketStore.getString("market1",marketStore.getString("desk",""));
            JSONObject packet=new JSONObject();
            packet.put("scrollY",String.valueOf(offset));
            if(field!=null)packet.put("core",field.getText().toString());
            for(String k:fields.keySet())if(!k.equals("secret"))packet.put(k,fields.get(k).getText().toString());
            for(String k:extra.keySet())packet.put(k,extra.get(k));extra.clear();
            settings.authorize(key,packet);
            view=new JSONObject(new String(update(saved.getBytes(UTF_8),key.getBytes(UTF_8),i,packet.toString().getBytes(UTF_8)),UTF_8));
            state=view.getJSONObject("state");saved=view.getString("session");
            marketStore.edit().putString("market1",view.getString("storage")).apply();
            JSONArray discard=view.getJSONArray("discard");
            for(int j=0;j<discard.length();j++)deleteFile(discard.getString(j));
            drawScreen();
            if(key.equals("deleteNow") && view.optString("route").equals("grace")){
                String text=view.getJSONArray("blocks").getJSONObject(0).getString("detail");
                notice(text);
                if(android.os.Build.VERSION.SDK_INT<33 || checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS)==0){
                    android.app.NotificationManager nm=getSystemService(android.app.NotificationManager.class);
                    nm.createNotificationChannel(new android.app.NotificationChannel("account","Account",3));
                    nm.notify(90,new android.app.Notification.Builder(this,"account").setSmallIcon(android.R.drawable.stat_notify_more)
                        .setContentTitle("Account deactivated").setContentText(text).setStyle(new android.app.Notification.BigTextStyle().bigText(text)).build());
                }
            }
            if(key.equals("restore"))getSystemService(android.app.NotificationManager.class).cancel(90);
            publishOrders(view.optJSONArray("alerts"));
            if(view.optBoolean("progress")){
                add(body,new ProgressBar(this),20);
                body.postDelayed(()->{if(!isDestroyed()&&!isFinishing()&&view.optBoolean("progress"))apply("o.result",0);},900);
            }
            if((pendingLink!=null || pendingNotice!=null) && view.optBoolean("signed") && !view.optBoolean("progress")){verifyPending();return;}
            ScrollView current=scroll;
            if(view.has("restoreOffset")){
                int restored=view.optInt("restoreOffset");
                current.post(()->current.scrollTo(0,restored));
            } else if(errorView!=null){
                View target=errorView;
                current.post(()->current.scrollTo(0,Math.max(0,target.getTop()-dp(14))));
            } else if(view.optString("route").equals("chat") && fields.containsKey("message") &&
                java.util.Arrays.asList("openRoom","sendChat","voiceNote","attached","located","o.chat","problem","chat","respondNow","respond").contains(key)){
                EditText box=fields.get("message");current.post(()->current.scrollTo(0,Math.max(0,box.getTop()-current.getHeight()/2)));
            } else if(old.equals(view.optString("route")+state.optString("page")+view.optString("orderPage")))
                current.post(()->current.scrollTo(0,offset));
        } catch(Exception e){
            // Only redraw the latest screen on retry. Never replay a payment or a submit.
            new android.app.AlertDialog.Builder(this).setMessage("Could not open this screen.")
                .setNegativeButton("Back",(d,n)->onBackPressed())
                .setPositiveButton("Try again",(d,n)->apply(view==null?"start":"refresh",0)).show();
        }
    }
    View errorView;
    class MarketScroll extends ScrollView {
        float downX,downY;
        boolean pulling;
        MarketScroll(){super(MainActivity.this);}
        @Override public boolean dispatchTouchEvent(MotionEvent e){
            int action=e.getActionMasked();
            if(action==MotionEvent.ACTION_DOWN){
                downX=e.getX();downY=e.getY();
                pulling=!canScrollVertically(-1) && view.optBoolean("signed") && !view.optBoolean("progress");
            }
            float dy=e.getY()-downY;
            if(action==MotionEvent.ACTION_CANCEL || dy < -dp(8) || Math.abs(e.getX()-downX)>dp(32))pulling=false;
            if(pulling && action==MotionEvent.ACTION_UP && dy>dp(86) && !canScrollVertically(-1)){
                pulling=false;
                MotionEvent cancel=MotionEvent.obtain(e);
                cancel.setAction(MotionEvent.ACTION_CANCEL);super.dispatchTouchEvent(cancel);cancel.recycle();
                ProgressBar spinner=new ProgressBar(MainActivity.this);
                body.addView(spinner,0,new LinearLayout.LayoutParams(MATCH,dp(36)));
                postOnAnimation(()->{if(scroll==this && !isDestroyed())apply("refresh",0);});
                return true;
            }
            return super.dispatchTouchEvent(e);
        }
    }
    void calendar(JSONObject b)throws JSONException{
        LinearLayout group=row(true);group.setBackground(bg(WHITE,20,0));pad(group,12,13);
        LinearLayout head=row(false);weight(head,txt(b.getString("title"),18,GREEN,true),0);
        for(int n:new int[]{-1,1}){
            TextView arrow=pill(n<0?"‹":"›",GREEN,MINT,0,36,22);bind(arrow,"month",n);head.addView(arrow,dp(40),dp(38));
        }
        add(group,head,0);
        int start=b.getInt("index"), length=Integer.parseInt(b.getString("detail"));
        JSONArray flags=b.getJSONArray("items");
        String days="",busy="";
        for(int i=0;i<flags.length();i++){
            String part=flags.optString(i);
            if(part.startsWith("busy:"))busy=part.substring(5);else days+=part;
        }
        for(int week=-1;week*7<start+length;week++){
            LinearLayout line=row(false);
            for(int day=0;day<7;day++){
                int num=week*7+day-start+1;boolean valid=num>0&&num<=length;
                boolean active=valid&&days.contains(""+day);
                String label=week==-1?new String[]{"M","T","W","T","F","S","S"}[day]:valid?String.valueOf(num):"";
                TextView cell=pill(label,active?GREEN:MUTED,active?MINT:WHITE,0,32,13);
                if(week>=0 && valid && num<=busy.length()){
                    char held=busy.charAt(num-1);
                    if(held=='2'||held=='1'){
                        cell.setBackground(bg(held=='2'?0xffd6dadd:0xffffd9a5,12,0));
                        cell.setContentDescription(label+(held=='2'?" fully booked":" partly booked"));
                    }
                }
                cell.setSingleLine(true);cell.setAutoSizeTextTypeUniformWithConfiguration(10,13,1,2);pad(cell,1,2);
                weight(line,cell,2);
            }
            add(group,line,4);
        }
        add(group,txt("Green · Working     Orange · Partial     Gray · Booked",12,GREEN,false),10);
        add(body,group,15);
    }
    void drawScreen() throws JSONException {
        palette();settings.secrets.clear();
        boolean en=state.getBoolean("english"); field=null;fields.clear();
        LinearLayout root=row(true);root.setBackgroundColor(PAPER);
        LinearLayout head=row(false);pad(head,20,9);
        TextView logo=pill("➤",GREEN,LIME,0,34,21);logo.setBackground(bg(LIME,24,0));logo.setRotation(-42);
        head.addView(logo,dp(34),dp(34));
        TextView brand=txt("hafi",29,INK,true);brand.setTypeface(Typeface.create("sans-serif-black",0));weight(head,brand,8);
        if(view.getBoolean("signed")&&!view.optString("route").equals("chat")&&!view.optString("route").equals("chats")){
            LinearLayout chats=row(false);pad(chats,7,3);chats.setBackground(bg(WHITE,24,0));
            ImageView icon=new ImageView(this);icon.setImageResource(android.R.drawable.sym_action_chat);icon.setColorFilter(GREEN);
            chats.addView(icon,dp(25),dp(25));
            int n=view.optInt("unread");
            if(n>0){
                HafiNavigationBar.Colors palette=new HafiNavigationBar.Colors(darkMode());
                TextView badge=pill(HafiNavigationBar.count(n),palette.onBadge,palette.badge,0,21,12);
                badge.setMinWidth(dp(22));
                chats.addView(badge);
            }
            chats.setMinimumHeight(dp(48));
            chats.setMinimumWidth(dp(48));
            chats.setGravity(Gravity.CENTER);
            bind(chats,"chats",0);
            chats.setContentDescription("Chats"+(n>0 ? ", "+n+(en?" unread":" non lus"):""));
            head.addView(chats);
        }
        boolean compact=getResources().getConfiguration().screenWidthDp<360 || getResources().getConfiguration().fontScale>1.2f;
        TextView demo=txt(en?"DEMO":"DÉMO",11,MUTED,true);pad(demo,12,0);if(!compact)head.addView(demo);
        if(!view.getString("back").equals("exit") && (!view.getBoolean("signed") || !java.util.Arrays.asList("shop","more","core").contains(view.optString("route")) || view.optString("route").equals("core") && !state.optString("page").equals("history"))){
            TextView back=pill("‹ Back",GREEN,WHITE,0,48,15);bind(back,"back",0);head.addView(back);
        } else if(view.getBoolean("signed")) {
            String[] codes={"EN","FR","SW","RN"};
            int locale=state.optInt("preferredLanguage",en?0:1);
            TextView lang=pill(codes[locale],GREEN,WHITE,0,48,14);lang.setMinWidth(dp(48));
            lang.setContentDescription("Language · "+codes[locale]);
            lang.setOnClickListener(v->new android.app.AlertDialog.Builder(this).setTitle("Language")
                .setSingleChoiceItems(new String[]{"English","Français","Kiswahili","Kirundi"},locale,(d,n)->{d.dismiss();act("prefLanguage",n);}).show());
            head.addView(lang);
        }
        add(root,head,0);
        errorView=null;scroll=new MarketScroll();body=row(true);pad(body,18,6);
        scroll.addView(body,MATCH,WRAP);root.addView(scroll,new LinearLayout.LayoutParams(MATCH,0,1));
        JSONArray blocks=view.getJSONArray("blocks");
        for(int j=0;j<blocks.length();j++) render(blocks.getJSONObject(j));
        body.setPadding(dp(18),dp(5),dp(18),dp(18));
        if(!view.getBoolean("signed")){
            configureWindow(false);
            if(shell!=null){
                shell=null;
                navigation=null;
            }
            setContentView(root);
            return;
        }
        if(shell==null){
            shell=row(true);
            navigation=new HafiNavigationBar(this,this::selectTab);
            appliedDark=darkMode();
            shell.addView(root,new LinearLayout.LayoutParams(MATCH,0,1));
            add(shell,navigation,0);
            configureWindow(true);
            if(android.os.Build.VERSION.SDK_INT>=30){
                // The signed-in window owns its insets. Count the IME and system
                // navigation area only once, including landscape side cutouts.
                shell.setOnApplyWindowInsetsListener((v,insets)->{
                    Insets bars=insets.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());
                    int keyboard=insets.getInsets(WindowInsets.Type.ime()).bottom;
                    v.setPadding(bars.left,bars.top,bars.right,Math.max(bars.bottom,keyboard));
                    return WindowInsets.CONSUMED;
                });
            }
            setContentView(shell);
            shell.requestApplyInsets();
        }else{
            shell.removeViewAt(0);
            shell.addView(root,0,new LinearLayout.LayoutParams(MATCH,0,1));
        }
        if(appliedDark!=darkMode()){appliedDark=darkMode();navigation.applyTheme();configureWindow(true);}
        int replies=ReplyBadges.unread(marketStore,state,view.optString("route"));
        navigation.setProfile(view.optString("initials"),view.optString("avatar"));
        navigation.update(view.getJSONArray("tabs"),view.getInt("tab"),view.optBoolean("replyAlerts")?replies:0,view.optInt("unread"),en);
    }

    LinearLayout shell;
    HafiNavigationBar navigation;
    private static final String[] TAB_ACTIONS={"ask","history","shop","profile","more"};

    private void selectTab(int index,boolean again){
        if(view.optBoolean("progress"))return;
        String route=view.optString("route");
        boolean tabRoot=route.equals("profile") || route.equals("shop") || route.equals("more") || route.equals("nearby")
            || (route.equals("core") && state.optString("page").equals(TAB_ACTIONS[index]));
        if(again && tabRoot){
            scroll.smoothScrollTo(0,0);
            return;
        }
        // Nested screens still use the existing tab route back to their root.
        act(TAB_ACTIONS[index],0);
    }

    private void configureWindow(boolean signed){
        Window window=getWindow();
        boolean dark=darkMode();
        int surface=signed ? new HafiNavigationBar.Colors(dark).surface : WHITE;
        if(signed)shell.setBackgroundColor(surface);
        window.setStatusBarColor(PAPER);
        window.setNavigationBarColor(surface);
        if(android.os.Build.VERSION.SDK_INT>=30){
            window.setDecorFitsSystemWindows(!signed);
            window.setNavigationBarContrastEnforced(false);
            WindowInsetsController controller=window.getInsetsController();
            if(controller!=null){
                int status=WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS;
                int nav=WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
                controller.setSystemBarsAppearance(dark ? 0 : status|nav,status|nav);
            }
        }else{
            // API 28–29 use the platform's fitted decor and adjustResize.
            window.getDecorView().setSystemUiVisibility(dark ? 0 : View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        }
    }

    @Override public void onConfigurationChanged(android.content.res.Configuration config){
        super.onConfigurationChanged(config);
        if(navigation!=null && appliedDark!=darkMode()){
            apply("refresh",0);
            configureWindow(true);
            shell.requestApplyInsets();
        }
    }
    void render(JSONObject b) throws JSONException {
        String k=b.getString("kind"),title=b.getString("title"),detail=b.getString("detail"),a=b.getString("action");
        int index=b.getInt("index");JSONArray opts=b.getJSONArray("items");
        if(settings.render(k,title,a,index,detail,opts))return;
        switch(k){
            case "audioFiles":break;
            case "bubble":{
                LinearLayout block=row(true);block.setBackground(bg(index==1?MINT:WHITE,18,0));pad(block,14,11);
                add(block,txt(title,12,MUTED,true),0);
                if(!detail.isEmpty())add(block,txt(detail,16,INK,false),6);
                LinearLayout.LayoutParams params=new LinearLayout.LayoutParams(MATCH,WRAP);
                params.topMargin=dp(12);if(index==1)params.leftMargin=dp(45);else params.rightMargin=dp(45);
                body.addView(block,params);break;
            }
            case "chatTools":{
                LinearLayout line=row(false);
                String[] actions={"image","locate","note"},names={"Photo","Location","Voice note"};
                for(int i=0;i<3;i++){
                    TextView button=pill(names[i],GREEN,MINT,0,44,14);bind(button,actions[i],0);weight(line,button,i==0?0:5);
                }
                add(body,line,9);break;
            }
            case "thread":{
                LinearLayout thread=row(false),text=row(true);pad(thread,13,14);thread.setBackground(bg(WHITE,17,0));
                String avatar=opts.optString(0);
                BitmapFactory.Options settings=new BitmapFactory.Options();settings.inSampleSize=4;
                Bitmap photo=MediaService.read(this,avatar,4);
                if(photo==null){
                    TextView letter=pill(title.isEmpty()?"?":title.substring(0,1),GREEN,MINT,0,44,20);
                    letter.setBackground(bg(MINT,24,0));thread.addView(letter,dp(44),dp(44));
                }else{
                    ImageView icon=new ImageView(this);icon.setImageBitmap(photo);icon.setScaleType(ImageView.ScaleType.CENTER_CROP);
                    icon.setBackground(bg(MINT,24,0));icon.setClipToOutline(true);thread.addView(icon,dp(44),dp(44));
                }
                TextView name=txt(title,16,INK,true);name.setMaxLines(1);TextView preview=txt(detail,14,MUTED,false);preview.setMaxLines(1);
                name.setEllipsize(android.text.TextUtils.TruncateAt.END);preview.setEllipsize(android.text.TextUtils.TruncateAt.END);
                add(text,name,0);add(text,preview,5);weight(thread,text,10);
                LinearLayout when=row(true);add(when,txt(opts.optString(1),11,MUTED,false),0);
                if(!opts.optString(2).equals("0"))add(when,pill(opts.optString(2),WHITE,GREEN,0,22,12),5);
                thread.addView(when);bind(thread,a,index);add(body,thread,10);break;
            }
            case "tools":{
                LinearLayout line=row(false);
                if(!a.equals("listing")&&!a.equals("evidence")){
                    TextView mic=pill("Voice",WHITE,GREEN,0,44,14);bind(mic,"voice",index);weight(line,mic,0);
                    String[] languages=new String[opts.length()];for(int i=0;i<opts.length();i++)languages[i]=opts.getString(i);
                    TextView lang=pill(title+" ▾",GREEN,MINT,0,44,13);
                    lang.setOnClickListener(v->new android.app.AlertDialog.Builder(this).setTitle("Voice language").setSingleChoiceItems(languages,index,(d,n)->{d.dismiss();act("voiceLanguage",n);}).show());
                    weight(line,lang,4);
                }
                if(!a.equals("offer") && pictureCount()<5){
                    TextView photos=pill(a.equals("listing")?"Photo":"Photos "+pictureCount()+"/5",GREEN,MINT,0,44,13);
                    bind(photos,"image",0);weight(line,photos,4);
                    TextView camera=pill("Camera",GREEN,MINT,0,44,13);bind(camera,"camera",0);weight(line,camera,4);
                }
                add(body,line,9);break;
            }
            case "photos":{
                HorizontalScrollView strip=new HorizontalScrollView(this);LinearLayout line=row(false);
                for(int i=0;i<opts.length();i++){
                    LinearLayout tile=row(true);pad(tile,4,3);
                    ImageView image=new ImageView(this);image.setScaleType(ImageView.ScaleType.CENTER_CROP);
                    BitmapFactory.Options settings=new BitmapFactory.Options();settings.inSampleSize=3;
                    image.setImageBitmap(BitmapFactory.decodeFile(getFileStreamPath(opts.getString(i)).getPath(),settings));
                    tile.addView(image,dp(86),dp(86));
                    if(!a.isEmpty()){
                        TextView remove=pill("Remove",GREEN,WHITE,0,40,13);bind(remove,a,i);add(tile,remove,3);
                    }
                    line.addView(tile);
                }
                strip.addView(line);add(body,strip,6);break;
            }
            case "field":{
                add(body,txt(title,14,INK,true),13);
                EditText box=new EditText(this);box.setTextSize(16);box.setTextColor(INK);box.setBackground(bg(WHITE,14,BORDER));
                pad(box,14,12);boolean multiline=java.util.Arrays.asList("description","askText","listingOffer","review","message","destination","reason","address","addressLine","terms","summary","rateNote").contains(a)||a.startsWith("reply")||a.startsWith("s.")||a.equals("support");
                box.setSingleLine(!multiline);box.setText(detail);
                if(a.equals("askText")){box.setHint("A ride, rice, an electrician…");box.setMinLines(2);}
                if(a.equals("address"))box.setHint("Address or "+opts.optString(0));
                if(a.equals("qty"))box.setHint("1");
                if(a.equals("walletPhone"))box.setInputType(InputType.TYPE_CLASS_PHONE);
                if(a.equals("low")||a.equals("high")||a.equals("qty"))box.setInputType(InputType.TYPE_CLASS_NUMBER);
                box.setContentDescription(title);
                if(a.equals("secret")||a.equals("otp"))box.setSaveEnabled(false);
                if(a.equals("secret"))box.setInputType(InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_PASSWORD);
                if(a.equals("login")&&view.optString("route").equals("signup"))box.setInputType(InputType.TYPE_CLASS_PHONE);
                if(a.equals("ratePrice")||a.equals("rateDays")||a.equals("rateMin")||a.equals("priceLow")||a.equals("priceHigh")||a.equals("stock")||a.endsWith("Fee")||a.equals("price")||a.equals("discount")||a.equals("withholding")||a.equals("received")||a.equals("offer")||a.equals("otp"))box.setInputType(InputType.TYPE_CLASS_NUMBER);
                if(a.equals("rate")||a.equals("rateVAT"))box.setInputType(InputType.TYPE_CLASS_NUMBER|InputType.TYPE_NUMBER_FLAG_DECIMAL);
                box.setFilters(new InputFilter[]{new InputFilter.LengthFilter(a.equals("description")||a.equals("askText")?600:150)});
                box.setOnFocusChangeListener((v,active)->{
                    if(active)v.postDelayed(()->{
                        if(v.isFocused())v.requestRectangleOnScreen(new Rect(0,0,v.getWidth(),Math.min(v.getHeight()+dp(64),scroll.getHeight())),false);
                    },280);
                });
                if("core".equals(view.optString("route")) && "ask".equals(state.optString("page")))watchAsk(box,a);
                fields.put(a,box);add(body,box,6);break;
            }
            case "switch":{
                Switch sw=new Switch(this);sw.setText(title);sw.setTextSize(16);sw.setTextColor(INK);sw.setChecked(index==1);
                sw.setOnClickListener(v->act(a,0));pad(sw,12,12);sw.setBackground(bg(WHITE,15,0));add(body,sw,12);break;
            }
            case "week":{
                LinearLayout line=row(false);
                for(int i=0;i<7;i++){
                    TextView cell=pill(new String[]{"M","T","W","T","F","S","S"}[i],GREEN,opts.toString().contains(""+i)?MINT:WHITE,BORDER,44,14);
                    bind(cell,"weekday",i);weight(line,cell,3);
                }
                add(body,line,7);break;
            }
            case "manage":{
                LinearLayout manage=row(false);
                TextView toggle=pill(title,GREEN,MINT,0,42,15);bind(toggle,"toggle",index);weight(manage,toggle,0);
                TextView remove=pill("Remove",0xffb22e24,WHITE,BORDER,42,15);bind(remove,"remove",index);weight(manage,remove,8);
                add(body,manage,6);break;
            }
            case "date":{
                TextView date=pill(title+"    "+detail+"    ▾",GREEN,WHITE,BORDER,48,16);
                date.setOnClickListener(v->chooseDay(a,index));add(body,date,10);break;
            }
            case "period":{
                String[] labels=new String[opts.length()];for(int j=0;j<opts.length();j++)labels[j]=opts.getString(j);
                TextView control=pill(title+"    "+detail+"    ▾",GREEN,WHITE,BORDER,48,16);
                control.setOnClickListener(v->new android.app.AlertDialog.Builder(this).setTitle(title).setSingleChoiceItems(labels,index,(d,n)->{d.dismiss();act(a,n);}).show());
                add(body,control,12);break;
            }
            case "calendar":calendar(b);break;
            case "disabled":{
                TextView off=pill(title,MUTED,0xffe2e5df,0,50,16);off.setEnabled(false);add(body,off,15);break;
            }

            case "metric": {
                boolean stack=getResources().getConfiguration().fontScale>1.25f;
                LinearLayout line=row(stack);pad(line,13,12);line.setBackground(bg(WHITE,14,0));
                TextView label=txt(title,15,INK,false),value=txt(detail,16,GREEN,true);
                if(stack){add(line,label,0);add(line,value,4);}
                else{weight(line,label,0);value.setGravity(Gravity.END);weight(line,value,6);}
                add(body,line,7);break;
            }
            case "balance":
            case "hero": {
                LinearLayout box=row(true);box.setBackground(bg(GREEN,23,0));pad(box,19,18);
                TextView city=txt(k.equals("balance")?"SELLER WALLET   /   NET BALANCE":"◎  BUJUMBURA",12,LIME,true);city.setLetterSpacing(0.13f);box.addView(city);
                TextView label=txt(title,29,WHITE,true);label.setTypeface(Typeface.DEFAULT_BOLD);add(box,label,8);
                add(box,txt(detail,14,MINT,false),6);add(body,box,0);break;
            }
            case "input": {
                add(body,txt(title,17,INK,true),16);
                field=new EditText(this);field.setSingleLine(true);field.setHint(detail);field.setTextSize(16);
                field.setTextColor(INK);field.setHintTextColor(MUTED);field.setBackground(bg(WHITE,15,BORDER));pad(field,15,13);
                boolean number=a.equals("price");field.setInputType(number?InputType.TYPE_CLASS_NUMBER:InputType.TYPE_CLASS_TEXT);
                field.setFilters(new InputFilter[]{new InputFilter.LengthFilter(number?9:90)});
                field.setText(opts.getString(0));field.setSelection(field.length());add(body,field,8);break;
            }
            case "choice":case "samples":{
                boolean sample=k.equals("samples");if(!sample&&!title.isEmpty())add(body,txt(title,17,INK,true),16);
                boolean stack=opts.length()>4 || (opts.length()>2 && (getResources().getConfiguration().fontScale>1.2f || getResources().getConfiguration().screenWidthDp<360));
                LinearLayout r=row(stack);
                for(int j=0;j<opts.length();j++){
                    String label=opts.getString(j);
                    boolean sel=j==index||sample&&state.optString("part").equals(label);
                    TextView v=pill(label,GREEN,sel?MINT:WHITE,sel?GREEN:BORDER,sample?38:44,sample?12:14);
                    bind(v,a,j);v.setSelected(sel);
                    if(stack)add(r,v,4);else weight(r,v,j==0?0:6);
                }
                add(body,r,9);break;
            }
            case "quantity":{
                LinearLayout r=row(false);pad(r,14,9);r.setBackground(bg(WHITE,16,0));
                weight(r,txt(title,17,INK,true),0);
                for(int j=-1;j<=1;j++){
                    TextView v=pill(j<0?"−":j==0?detail:"+",INK,0,0,40,j==0?17:23);
                    if(j!=0){v.setContentDescription(j<0?"−1":"+1");if(a.equals("o.adjust"))bind(v,j<0?"o.less":"o.more",index);else bind(v,a,j);v.setBackground(bg(j<0?PAPER:MINT,24,0));}
                    v.setMinWidth(dp(40));r.addView(v,WRAP,WRAP);
                }
                add(body,r,14);break;
            }
            case "event":{
                LinearLayout event=row(false);pad(event,10,4);
                event.addView(pill("✓",GREEN,MINT,0,28,16),dp(28),dp(28));
                LinearLayout labels=row(true);
                add(labels,txt(title,16,INK,true),0);add(labels,txt(detail,13,MUTED,false),2);
                weight(event,labels,12);add(body,event,8);break;
            }
            case "card":case "row":{
                LinearLayout r=row(false),col=row(true);boolean tap=k.equals("row");
                r.setBackground(bg(tap?WHITE:MINT,18,0));pad(r,18,17);
                add(col,txt(title,20,INK,true),0);add(col,txt(detail,14,MUTED,false),6);
                weight(r,col,0);if(tap){if(a.equals("noticeOrder"))r.setOnClickListener(v->{extra.put("result",opts.optString(0));act(a,0);});else bind(r,a,index);r.addView(txt("›",27,GREEN,true));}add(body,r,14);break;
            }
            case "button":case "link":{
                boolean primary=k.equals("button");
                TextView v=pill(title+(primary?"   →":""),primary?WHITE:GREEN,primary?GREEN:MINT,0,primary?54:44,16);
                bind(v,a,index);add(body,v,primary?17:12);break;
            }
            default:{
                TextView v=txt(title,13,k.equals("error")?0xffa12d16:MUTED,false);
                if(k.equals("error"))errorView=v;
                v.setGravity(Gravity.CENTER);add(body,v,13);
            }
        }
    }
}
