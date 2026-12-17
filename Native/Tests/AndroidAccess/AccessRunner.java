package bi.hafi.nativepreview;
import android.app.*;
import android.widget.*;
import android.view.*;
import android.os.*;
import android.content.*;
import org.json.*;
// Runs only in the debug instrumentation process. Use a seeded local demo account.
public class AccessRunner extends Instrumentation {
    MainActivity a; Bundle args;
    private SharedPreferences testStore;
    String report="";
    public void onCreate(Bundle b){args=b;start();}
    @Override public void callActivityOnCreate(Activity activity,Bundle state){
        if(activity instanceof MainActivity)((MainActivity)activity).marketStore=testStore;
        super.callActivityOnCreate(activity,state);
    }
    void act(String key,int index){runOnMainSync(()->a.act(key,index));waitForIdleSync();}
    void go(String key,String expect){act(key,0);check(expect);}
    void back(String expect){
        sendKeyDownUpSync(KeyEvent.KEYCODE_BACK);
        // Back is delivered asynchronously. On a busy host it can take longer than the first 220 ms.
        SystemClock.sleep(220);waitForIdleSync();
        for(int n=0;n<28 && !route().equals(expect);n++){SystemClock.sleep(100);waitForIdleSync();}
        check(expect);
    }
    String route(){
        String route=a.view.optString("route"),order=a.view.optString("orderPage");
        return order.isEmpty()?route:route+"/"+order;
    }
    void check(String expect){
        String route=route();
        if(!route.equals(expect))throw new AssertionError("expected "+expect+" found "+route);
        runOnMainSync(()->a.scroll.fullScroll(View.FOCUS_DOWN));
        SystemClock.sleep(300);waitForIdleSync();
        runOnMainSync(()->a.scroll.scrollTo(0,a.body.getHeight()));
        waitForIdleSync();
        View end=a.body.getChildAt(a.body.getChildCount()-1);
        int[] loc=new int[2],pane=new int[2];
        end.getLocationOnScreen(loc);a.scroll.getLocationOnScreen(pane);
        if(a.scroll.canScrollVertically(1)||a.scroll.getHeight()<=0||loc[1]+end.getHeight()>pane[1]+a.scroll.getHeight()+1)
            throw new AssertionError("last item blocked on "+route);
        report+=" "+route;
    }
    int find(String action,String text) {
        JSONArray blocks=a.view.optJSONArray("blocks");
        for(int i=0;i<blocks.length();i++){
            JSONObject block=blocks.optJSONObject(i);
            if(action.equals(block.optString("action")) &&
                    (block.optString("title")+" "+block.optString("detail")).contains(text))
                return block.optInt("index");
        }
        throw new AssertionError("Missing "+action+" "+text);
    }
    void open(String action,String text,String expected){
        act(action,find(action,text));
        check(expected);
    }
    void askUnderstanding() throws Exception {
        go("ask","core");
        EditText input=a.fields.get("askText");
        runOnMainSync(()->{
            input.requestFocus();
            input.setText("Help");
            input.setText("2 bags of rice in Kinama today under 15 000 FBu");
            input.setSelection(2);
        });
        for(int n=0;n<60;n++){
            waitForIdleSync();
            if("15000".equals(a.fields.get("high").getText().toString()))break;
            SystemClock.sleep(100);
        }
        if(a.fields.get("askText")!=input || !input.isFocused() || input.getSelectionStart()!=2)
            throw new AssertionError("Preview replaced the active editor");
        if(!"15000".equals(a.fields.get("high").getText().toString()) ||
                !"Kinama".equals(a.fields.get("address").getText().toString()) ||
                !"2".equals(a.fields.get("qty").getText().toString()))
            throw new AssertionError("Missing automatic Ask suggestions");
        JSONArray blocks=a.view.getJSONArray("blocks");
        String match="";
        for(int i=0;i<blocks.length();i++){
            String action=blocks.getJSONObject(i).optString("action");
            if(action.startsWith("matchChat.")){match=action;break;}
        }
        if(match.isEmpty())throw new AssertionError("No matching rice listing");
        go(match,"chat");
        find("","Awaiting offer");
        back("core");
        int before=a.state.getJSONArray("orders").length();
        go(match,"chat");
        back("core");
        if(a.state.getJSONArray("orders").length()!=before)throw new AssertionError("Duplicate enquiry");
        EditText restored=a.fields.get("askText");
        runOnMainSync(()->{
            a.fields.get("high").setText("18000");
            restored.setText("3 bags of rice in Kinama today under 20 000 FBu");
            a.act("submit",0);
        });
        SystemClock.sleep(600);
        waitForIdleSync();
        JSONArray orders=a.state.getJSONArray("orders");
        JSONObject sent=orders.getJSONObject(0);
        if(!"offers".equals(a.state.optString("page")) || orders.length()!=before+1 ||
                sent.optInt("amount")!=3 || sent.optInt("budgetHigh")!=18000 ||
                !"rice".equals(sent.optString("itemKey")))
            throw new AssertionError("Expected one Ask with the latest text and manual budget");
        report+=" ask/preview/focus/single-send";
    }
    String action(String prefix) throws Exception {
        JSONArray blocks=a.view.getJSONArray("blocks");
        for(int i=0;i<blocks.length();i++){
            String action=blocks.getJSONObject(i).optString("action");
            if(action.startsWith(prefix))return action;
        }
        return "";
    }
    // Sold-out seeded mangoes offer the past seller. Consent opens an empty chat with an editable prompt.
    void pastSellers() throws Exception {
        go("ask","core");
        EditText input=a.fields.get("askText");
        runOnMainSync(()->{input.requestFocus();input.setText("Mangoes in Kinama");});
        String past="";
        for(int n=0;n<60 && past.isEmpty();n++){
            waitForIdleSync();
            past=action("pastSeller.");
            if(past.isEmpty())SystemClock.sleep(100);
        }
        if(past.isEmpty())throw new AssertionError("No past seller");
        find("","Nothing found right now");
        find("","This seller sold it before. Would you like to ask if they have more?");
        if(!action("matchChat.").isEmpty())throw new AssertionError("Sold-out listing offered as stock");
        go(past,"chat");
        if(!"Hello, do you have mango available now?".equals(a.fields.get("message").getText().toString()))
            throw new AssertionError("Missing prefilled enquiry");
        find("","Awaiting offer");
        JSONArray blocks=a.view.getJSONArray("blocks");
        for(int i=0;i<blocks.length();i++)
            if("bubble".equals(blocks.getJSONObject(i).optString("kind")))throw new AssertionError("Enquiry sent without consent");
        int before=a.state.getJSONArray("orders").length();
        back("core");go(past,"chat");back("core");
        if(a.state.getJSONArray("orders").length()!=before)throw new AssertionError("Duplicate past-seller enquiry");
        report+=" ask/past-seller/consent";
    }
    String value(String field){return a.fields.get(field).getText().toString();}
    // A dictated offer fills the editor. The missing count is asked for and only a confirmed review saves.
    void listingOffer() throws Exception {
        go("shop","shop");act("role",0);check("shop");
        go("add","editor");
        find("","What are you selling?");find("offer","");
        runOnMainSync(()->{a.extra.put("result","Mangoes, 500 each");a.apply("dictated",0);});
        waitForIdleSync();check("editor");
        if(!value("listingOffer").equals("Mangoes, 500 each")||!value("name").equals("Mangoes")||
                !value("price").equals("500")||!value("unit").equals("piece")||!value("stock").isEmpty())
            throw new AssertionError("Offer did not fill the editor");
        find("","How many are in stock?");
        runOnMainSync(()->{a.fields.get("summary").setText("Fresh mangoes");a.fields.get("description").setText("Ripe mangoes");});
        go("saveListing","editor");find("","How many are in stock?");
        runOnMainSync(()->a.fields.get("stock").setText("40"));
        go("saveListing","editor");
        find("","Check before saving · Mangoes · 500 BIF per piece · 40 in stock");
        find("saveListing","Confirm and save");
        go("saveListing","shop");find("edit","Mangoes");
        report+=" listing/offer/review";
    }
    String firstMatch() throws Exception {
        JSONArray blocks=a.view.getJSONArray("blocks");
        for(int i=0;i<blocks.length();i++){
            JSONObject block=blocks.getJSONObject(i);
            if(block.optString("action").startsWith("matchChat."))return block.optString("detail");
        }
        return "";
    }
    String awaitFirstMatch(String shop) throws Exception {
        String top="";
        for(int n=0;n<60 && !top.startsWith(shop);n++){
            waitForIdleSync();
            top=firstMatch();
            if(!top.startsWith(shop))SystemClock.sleep(100);
        }
        if(!top.startsWith(shop))throw new AssertionError("Expected "+shop+" first, found "+top);
        return top;
    }
    // Rating the seeded completed milk purchase moves that seller ahead of an unrated equal in the same Ask.
    void ratingRanking() throws Exception {
        go("ask","core");
        EditText input=a.fields.get("askText");
        runOnMainSync(()->{input.requestFocus();input.setText("Fresh milk in Kinama");});
        awaitFirstMatch("Laiterie Amahoro · No ratings");
        go("shop","shop");act("role",1);check("shop");
        go("ordersBuyer","orders/queue");act("o.tab",1);check("orders/queue");
        open("o.open","Fresh milk","orders/detail");
        go("o.rate","rating");
        act("stars",4);check("rating");act("serviceStars",4);check("rating");
        go("saveReview","orders/detail");
        find("o.rate","Edit rating");
        find("","Your rating counts toward this shop’s ranking.");
        back("orders/queue");back("shop");
        go("ask","core");
        EditText again=a.fields.get("askText");
        if(!"Fresh milk in Kinama".equals(again.getText().toString()))
            runOnMainSync(()->{again.requestFocus();again.setText("Fresh milk in Kinama");});
        awaitFirstMatch("Ferme Ubuntu · 5.0 ★ · 1 ratings");
        report+=" rating/ranking";
    }
    void keyboard(){
        runOnMainSync(()->{
            EditText name=a.fields.get("description");
            name.setText("This is a very long service description for a service provider in central Bujumbura.\nSecond line of the service description.\nThird line with approximate opening hours and price.");
            name.requestFocus();
            a.getSystemService(android.view.inputmethod.InputMethodManager.class).showSoftInput(name,0);
        });
        SystemClock.sleep(650);waitForIdleSync();
        if(!a.fields.get("description").getGlobalVisibleRect(new android.graphics.Rect()))
            throw new AssertionError("keyboard hid description");
        check("editor");
        runOnMainSync(()->a.getSystemService(android.view.inputmethod.InputMethodManager.class)
            .hideSoftInputFromWindow(a.scroll.getWindowToken(),0));
        SystemClock.sleep(450);
    }
    void navigation() throws Exception {
        HafiNavigationBar bar=a.navigation;
        if(bar.getChildCount()!=5)throw new AssertionError("expected five tabs");
        for(int i:new int[]{1,2,3,4,0}){
            final View tab=bar.getChildAt(i);
            runOnMainSync(tab::performClick);
            SystemClock.sleep(350);waitForIdleSync();
            if(bar!=a.navigation || !tab.isSelected() || a.view.getInt("tab")!=i
                    || tab.getWidth()<a.dp(48) || tab.getHeight()<a.dp(48)
                    || !tab.getContentDescription().toString().startsWith(a.view.getJSONArray("tabs").getString(i)))
                throw new AssertionError("navigation target "+i);
            if(i==1 && tab.getContentDescription().toString().contains(","))
                throw new AssertionError("My Asks did not clear the responses badge");
            check(new String[]{"core","core","shop","profile","more"}[i]);
            if(i==3)find("month","");
            if(i==4){
                JSONArray blocks=a.view.getJSONArray("blocks");
                for(int n=0;n<blocks.length();n++)
                    if("profile".equals(blocks.getJSONObject(n).optString("action")))throw new AssertionError("Profile in More");
                find("settings","");
            }
            int[] nav=new int[2],pane=new int[2];
            bar.getLocationOnScreen(nav);a.scroll.getLocationOnScreen(pane);
            if(pane[1]+a.scroll.getHeight()>nav[1])throw new AssertionError("navigation covers content");
            ScrollView original=a.scroll;
            runOnMainSync(tab::performClick);
            SystemClock.sleep(450);waitForIdleSync();
            if(original!=a.scroll || original.getScrollY()!=0)throw new AssertionError("tab reselect "+i);
            if(i==3){
                back("shop");
                if(!bar.getChildAt(2).isSelected())throw new AssertionError("Back from Profile");
            }
        }
        if(!HafiNavigationBar.count(0).isEmpty() || !HafiNavigationBar.count(99).equals("99")
                || !HafiNavigationBar.count(100).equals("99+"))throw new AssertionError("badge formatting");
        SharedPreferences prefs=a.getSharedPreferences("nav-test",Context.MODE_PRIVATE);
        String id=java.util.UUID.randomUUID().toString();
        JSONArray replies=new JSONArray().put(new JSONObject().put("seller",1));
        JSONObject request=new JSONObject().put("key",id).put("quotes",replies);
        JSONObject desk=new JSONObject().put("page","ask").put("orders",new JSONArray().put(request));
        try{
            if(ReplyBadges.unread(prefs,desk,"core")!=1)throw new AssertionError("missing response");
            desk.put("page","history");
            if(ReplyBadges.unread(prefs,desk,"core")!=0)throw new AssertionError("read response");
            replies.getJSONObject(0).put("thread","test-thread");
            if(ReplyBadges.unread(prefs,desk,"chat")!=0)throw new AssertionError("chat counted as new reply");
            replies.put(new JSONObject().put("seller",2));
            if(ReplyBadges.unread(prefs,desk,"shop")!=1)throw new AssertionError("later response");
            request.put("collected",false);
            if(ReplyBadges.unread(prefs,desk,"shop")!=0)throw new AssertionError("closed request");
        }finally{prefs.edit().remove("seenReply."+id+".1").apply();}
        report+=" navigation/targets/reselect/badges";
    }
    // Use a throwaway account in the runner's isolated store.
    void profiles() throws Exception {
        String start=java.util.UUID.randomUUID().toString(),next=start+"a1";
        String phone="257"+String.valueOf(System.currentTimeMillis()).substring(5);
        String[] files=new String[2];
        try {
            go("signup","signup");
            runOnMainSync(()->{a.fields.get("login").setText(phone);a.fields.get("secret").setText(start);});
            go("auth","otp");
            String code=a.view.optJSONArray("blocks").getJSONObject(1).getString("title").replaceAll("[^0-9]","");
            runOnMainSync(()->a.fields.get("otp").setText(code));go("verify","names");
            runOnMainSync(()->{a.fields.get("first").setText("Test");a.fields.get("last").setText("Account");});
            go("register","core");go("profile","profile");
            for(int i=0;i<2;i++){
                final int type=i;
                AlertDialog[] crop=new AlertDialog[1];
                runOnMainSync(()->crop[0]=MediaService.crop(a,MediaService.read(a,type==0?"seed-portrait":"seed-user-landscape",1),type));
                waitForIdleSync();
                runOnMainSync(()->crop[0].getButton(AlertDialog.BUTTON_POSITIVE).performClick());
                waitForIdleSync();SystemClock.sleep(300);
                files[i]=a.view.getJSONArray("blocks").getJSONObject(0).getJSONArray("items").getString(1-i);
                if(files[i].isEmpty() || !a.view.getString("storage").contains(files[i]))throw new AssertionError("missing media");
                android.graphics.Bitmap cropped=MediaService.read(a,files[i],1);
                if(cropped.getWidth()!=cropped.getHeight()*(i==0?1:3))throw new AssertionError("crop ratio");
                act("removeImage",i);
                if(a.view.getString("storage").contains(files[i]) || a.getFileStreamPath(files[i]).exists())throw new AssertionError("remove media");
            }
            go("shop","shop");go("shops","shops");go("shopProfile","shopProfile");
            files[0]=MediaService.save(a,MediaService.read(a,"seed-store",1));
            a.extra.put("result",files[0]);act("profileImage",0);
            runOnMainSync(()->{
                a.fields.get("s.name").setText("Test market");
                a.fields.get("s.address").setText("Kinama");
                a.fields.get("s.phone").setText(phone);
                a.fields.get("s.category").setText("Goods");
                a.fields.get("holder").setText("Test Account");
            });
            act("shopStatus",0);
            runOnMainSync(()->a.settings.secrets.get("destinationNumber").setText("25700005555"));
            go("saveShop","shopProfile");find("","Shop profile saved");
            if(a.saved.contains("25700005555"))throw new AssertionError("unmasked payout");
            open("reviews","Public shop","reviews");find("","Test market");
            go("more","more");go("settings","settings");
            act("theme",2);if(!a.darkMode())throw new AssertionError("theme");
            go("changePassword","changePassword");
            runOnMainSync(()->{
                a.settings.secrets.get("currentSecret").setText(start);
                a.settings.secrets.get("nextSecret").setText(next);
                a.settings.secrets.get("againSecret").setText(next);
            });
            go("secureSave","settings");
            if(a.saved.contains(start))throw new AssertionError("plain text");
            go("deleteWarning","deleteWarning");go("blockers","blockers");go("deleteFinal","deleteFinal");
            runOnMainSync(()->{
                a.fields.get("word").setText("DELETE");
                a.settings.secrets.get("currentSecret").setText(next);
                a.apply("deleteNow",0);
            });
            check("grace");go("logout","signin");
            runOnMainSync(()->{a.fields.get("login").setText(phone);a.fields.get("secret").setText(next);});
            go("auth","grace");go("restore","core");
        } finally {
            for(String file:files)if(file!=null)a.deleteFile(file);
        }
    }
    public void onStart(){
        Bundle result=new Bundle();
        try{
            // Let the normal startup path seed fresh orders before any acceptance deadlines expire.
            testStore=getTargetContext().getSharedPreferences("access-runner",Context.MODE_PRIVATE);
            if(!testStore.edit().clear().commit())throw new AssertionError("Cannot reset test marketplace");
            Intent i=getTargetContext().getPackageManager().getLaunchIntentForPackage("bi.hafi.nativepreview");
            a=(MainActivity)startActivitySync(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
            if(a.marketStore!=testStore)throw new AssertionError("Test marketplace was not installed");
            for(int n=0;n<80 && a.view==null;n++)SystemClock.sleep(125);
            waitForIdleSync();
            report=a.getResources().getConfiguration().screenWidthDp+"dp font="+a.getResources().getConfiguration().fontScale;
            check("signin");go("signup","signup");back("signin");
            if("true".equals(args.getString("profiles"))){
                profiles();result.putString("passed",report);finish(Activity.RESULT_OK,result);return;
            }
            if(!args.containsKey("account") || !args.containsKey("demo")){
                // Manual sign-in keeps credentials out of scripts and shell history.
                for(int n=0;n<480 && !a.view.optBoolean("signed");n++)SystemClock.sleep(250);
                waitForIdleSync();check("core");
            }else{
                runOnMainSync(()->{a.fields.get("login").setText(args.getString("account"));a.fields.get("secret").setText(args.getString("demo"));});
                go("auth","core");
            }
            if("true".equals(args.getString("blockers"))){
                go("more","more");go("settings","settings");go("deleteWarning","deleteWarning");
                go("cancelDelete","settings");go("deleteWarning","deleteWarning");go("blockers","blockers");
                if(a.view.optInt("tab")!=4)throw new AssertionError("wrong settings tab");
                find("ordersBuyer","Active orders");find("ordersSeller","Active orders");
                open("ordersWallet","Commission owed","orders/wallet");back("blockers");
                open("ordersBuyer","Active orders","orders/queue");back("blockers");
                go("cancelDelete","settings");
                result.putString("passed",report);finish(Activity.RESULT_OK,result);return;
            }
            navigation();
            if("true".equals(args.getString("navbar"))){
                result.putString("passed",report);finish(Activity.RESULT_OK,result);return;
            }
            go("history","core");go("open","core");back("core");
            go("nearby","nearby");go("shop","shop");go("edit","editor");keyboard();
            go("newRate","rateEditor");back("editor");
            go("chats","chats");back("editor");back("shop");
            go("ordersSeller","orders/queue");
            open("o.open","Placed","orders/detail");
            find("o.decline","Decline order");
            back("orders/queue");
            for(int t=1;t<4;t++){act("o.tab",t);check("orders/queue");}
            open("o.open","Refund requested","orders/detail");
            go("o.refuse","orders/issue");back("orders/detail");back("orders/queue");back("shop");
            go("ordersRider","orders/queue");back("shop");go("ordersFees","orders/fees");back("shop");
            go("listBills","documents");go("showDocument","document");back("documents");back("shop");
            act("role",1);check("shop");go("ordersBuyer","orders/queue");
            open("o.open","Disputed","orders/detail");back("orders/queue");
            act("o.tab",1);check("orders/queue");
            open("o.open","Rice","orders/detail");go("o.rate","rating");back("orders/detail");
            go("o.bill","document");go("billRef","orders/detail");back("document");back("orders/detail");
            go("o.return","orders/issue");back("orders/detail");back("orders/queue");
            act("o.tab",2);check("orders/queue");back("shop");go("ordersCart","orders/cart");back("shop");
            open("details","Equipment rental","details");
            act("selectDuration",1);go("purchase","orders/checkout");
            runOnMainSync(()->a.fields.get("destination").setText("Bujumbura, Kinama"));
            go("o.pay","orders/pay");act("o.failPayment",0);
            SystemClock.sleep(1500);waitForIdleSync();check("orders/failed");
            go("o.retry","orders/pay");back("orders/checkout");back("details");
            open("reviews","","reviews");back("details");back("shop");
            go("more","more");
            for(String k:new String[]{"alerts","settings","historyBills","reports","favorites","chats"}){
                go(k,k);
                if(k.equals("reports"))for(int p=0;p<5;p++){act("period",p);check(k);}
                if(k.equals("alerts")){
                    go("refresh","alerts");
                    // The seeded demo listing asks for a stock check. It opens the editor and is confirmed once.
                    open("noticeStock","PVC elbow 25 mm","editor");back("alerts");
                    act("confirmStock",find("confirmStock",""));check("alerts");
                    JSONArray after=a.view.optJSONArray("blocks");
                    for(int n=0;n<after.length();n++)
                        if("confirmStock".equals(after.optJSONObject(n).optString("action")))throw new AssertionError("stock reminder still open");
                    find("noticeStock","PVC elbow 25 mm");
                }
                if(k.equals("chats")){go("openRoom","chat");back("chats");}
                back("more");
            }
            askUnderstanding();
            pastSellers();
            listingOffer();
            ratingRanking();
            result.putString("passed",report);finish(Activity.RESULT_OK,result);
        }catch(Throwable t){result.putString("failed",report+" "+t);finish(Activity.RESULT_CANCELED,result);}
    }
}
