package bi.hafi.nativepreview;

import android.app.AlertDialog;
import android.content.Intent;
import android.graphics.Color;
import android.text.InputType;
import android.view.*;
import android.widget.*;
import org.json.*;
import java.util.*;

final class SettingsControls {
    final MainActivity a;
    final Map<String,EditText> secrets=new HashMap<>();
    int cropType=-1;
    boolean checking;
    SettingsControls(MainActivity activity){a=activity;}
    String value(String key){return secrets.containsKey(key)?secrets.get(key).getText().toString():"";}
    String salt(String login)throws JSONException{
        JSONObject m=new JSONObject(a.view.getString("storage"));JSONArray users=m.getJSONArray("members");
        if(login==null)return users.getJSONObject(m.getInt("current")).optString("identity");
        String id=login.trim().toLowerCase(Locale.ROOT);
        if(!id.contains("@"))id=id.replaceAll("[^0-9]","");
        for(int i=0;i<users.length();i++){
            JSONObject user=users.getJSONObject(i),info=user.optJSONObject("details");
            if(info!=null && !id.isEmpty() && (id.equals(info.optString("phone")) || id.equals(info.optString("email"))))return user.optString("identity");
        }
        return id;
    }
    boolean[] rules(){
        JSONArray policy=a.view.optJSONArray("policy");String next=value("nextSecret");
        return new boolean[]{next.codePointCount(0,next.length())>=policy.optInt(0),
            next.codePoints().filter(Character::isLetter).count()>=policy.optInt(1),
            next.codePoints().filter(Character::isDigit).count()>=policy.optInt(2),
            policy.optInt(3)==0 || (!next.isEmpty() && !next.equals(value("currentSecret")))};
    }
    void authorize(String key,JSONObject packet)throws Exception{
        if(key.equals("auth")){
            packet.put("secret",a.derive(salt(packet.optString("login")),a.fields.get("secret").getText().toString()));
        }else if(key.equals("deleteNow")||key.equals("saveShop")||key.equals("secureSave")){
            String login=a.view.optString("route").equals("resetCode")?new JSONObject(a.saved).optString("pendingNumber"):null;
            String identity=salt(login);
            packet.put("authProof",a.derive(identity,value("currentSecret")));
            if(key.equals("saveShop"))packet.put("destinationNumber",value("destinationNumber"));
            if(key.equals("secureSave")){
                String next=a.derive(identity,value("nextSecret"));boolean ok=true;
                for(boolean good:rules())ok&=good;
                packet.put("valid",ok?"1":"0");packet.put("nextProof",next);
                packet.put("matchProof",value("nextSecret").equals(value("againSecret"))?next:"");
            }
        }
    }
    boolean intercept(String key,int i){
        if(key.equals("allOut") || key.equals("deleteNow")){
            boolean delete=key.equals("deleteNow");
            if(delete && (!"DELETE".equals(a.fields.get("word").getText().toString()) || value("currentSecret").isEmpty())){
                a.notice("Type DELETE and enter your password.");return true;
            }
            AlertDialog dialog=new AlertDialog.Builder(a).setMessage(delete?a.view.optString("prompt"):"Sign out of all devices? Other sessions are simulated.")
                .setNegativeButton("Cancel",null).setPositiveButton(delete?"Yes, delete my account":"Sign Out",(d,n)->a.apply(key,i)).show();
            dialog.getButton(AlertDialog.BUTTON_POSITIVE).setTextColor(0xffb32828);return true;
        }
        return false;
    }
    void media(String title,int index){
        int type=index/2;
        TextView button=a.pill(title+"   ▾",a.GREEN,a.MINT,0,48,16);
        button.setOnClickListener(v->new AlertDialog.Builder(a).setTitle(title)
            .setItems(index%2==1?new String[]{"Camera","Photo library","Remove"}:new String[]{"Camera","Photo library"},(d,n)->{
                if(n==2){a.apply("removeImage",type);return;}
                cropType=type;a.capture(n==0?MainActivity.CAMERA:MainActivity.IMAGE);
            }).show());
        a.add(a.body,button,10);
    }
    boolean render(String kind,String title,String action,int index,String detail,JSONArray opts){
        int red=a.darkMode()?0xffff928a:0xffb02725;
        switch(kind){
        case "version":
            String version="1.0";
            try{version=a.getPackageManager().getPackageInfo(a.getPackageName(),0).versionName;}catch(Exception ignored){}
            a.add(a.body,a.txt(title+" · "+version,16,a.INK,false),10);break;
        case "section":case "warning":
            a.add(a.body,a.txt(title,kind.equals("warning")?25:19,kind.equals("warning")||title.equals("Danger zone")?red:a.GREEN,true),24);break;
        case "danger":{
            TextView button=a.pill(title,red,a.WHITE,red,52,16);a.bind(button,action,0);a.add(a.body,button,12);break;
        }
        case "profileHeader":{
            FrameLayout header=new FrameLayout(a);
            ImageView cover=new ImageView(a);cover.setScaleType(ImageView.ScaleType.CENTER_CROP);
            cover.setBackground(a.bg(a.MINT,18,0));cover.setClipToOutline(true);
            cover.setImageBitmap(MediaService.read(a,opts.optString(0),1));
            header.addView(cover,-1,a.dp(118));
            FrameLayout.LayoutParams params=new FrameLayout.LayoutParams(a.dp(88),a.dp(88));
            params.topMargin=a.dp(66);params.leftMargin=a.dp(16);
            header.addView(MediaService.avatar(a,opts.optString(1),title,88),params);
            a.add(a.body,header,6);break;
        }
        case "portrait":{
            LinearLayout row=a.row(false);row.addView(MediaService.avatar(a,opts.optString(0),detail,36),a.dp(36),a.dp(36));
            a.weight(row,a.txt(title,16,a.INK,true),10);a.add(a.body,row,14);break;
        }
        case "media":media(title,index);break;
        case "permission":{
            String permission=title.equals("Location")?android.Manifest.permission.ACCESS_COARSE_LOCATION:
                title.equals("Camera")?android.Manifest.permission.CAMERA:android.Manifest.permission.RECORD_AUDIO;
            String status=title.equals("Photos")?"System picker":a.checkSelfPermission(permission)==0?"Allowed":"Not allowed";
            TextView item=a.pill(title+"  ·  "+status+"  ↗",a.GREEN,a.WHITE,0,50,15);
            item.setOnClickListener(v->{
                checking=true;
                a.startActivity(new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,android.net.Uri.parse("package:"+a.getPackageName())));
            });
            a.add(a.body,item,10);break;
        }
        case "privateField":{
            a.add(a.body,a.txt(title,14,a.INK,true),14);
            LinearLayout row=a.row(false);
            EditText box=new EditText(a);box.setSingleLine(true);box.setTextColor(a.INK);
            box.setSaveEnabled(false);box.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO);
            box.setContentDescription(title);box.setBackground(a.bg(a.WHITE,14,a.BORDER));a.pad(box,12,12);
            box.setInputType(action.equals("destinationNumber")?InputType.TYPE_CLASS_NUMBER|InputType.TYPE_NUMBER_VARIATION_PASSWORD:InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_PASSWORD);
            secrets.put(action,box);a.weight(row,box,0);
            TextView show=a.pill("Show",a.GREEN,a.MINT,0,48,14);
            show.setOnClickListener(v->{
                boolean reveal=box.getTransformationMethod()!=null;
                box.setTransformationMethod(reveal?null:android.text.method.PasswordTransformationMethod.getInstance());
                box.setSelection(box.length());show.setText(reveal?"Hide":"Show");
            });
            row.addView(show);a.add(a.body,row,6);break;
        }
        case "rules":{
            TextView rules=a.txt("",15,a.INK,false);a.add(a.body,rules,14);
            Runnable update=()->{
                boolean[] valid=rules();
                String[] labels={"At least "+a.view.optJSONArray("policy").optInt(0)+" characters","One letter","One number","Different from current password"};
                StringBuilder text=new StringBuilder();
                for(int j=0;j<(secrets.containsKey("currentSecret")?4:3);j++)text.append(valid[j]?"✓  ":"○  ").append(labels[j]).append("\n");
                rules.setText(text.toString());
            };
            for(EditText box:secrets.values())box.addTextChangedListener(new android.text.TextWatcher(){
                public void beforeTextChanged(CharSequence s,int start,int count,int after){}
                public void onTextChanged(CharSequence s,int start,int before,int count){update.run();}
                public void afterTextChanged(android.text.Editable e){}
            });
            update.run();break;
        }
        default:return false;
        }
        return true;
    }
}
