package bi.hafi.nativepreview;

import android.content.SharedPreferences;
import org.json.JSONArray;
import org.json.JSONObject;

/** Local read state for the signed-in desk only. Chat messages have their own read flags. */
final class ReplyBadges {
    private ReplyBadges() {}

    static int unread(SharedPreferences preferences, JSONObject desk, String route) {
        JSONArray orders=desk.optJSONArray("orders");
        if(orders==null)return 0;
        boolean list="core".equals(route) && "history".equals(desk.optString("page"));
        boolean detail="core".equals(route) && "offers".equals(desk.optString("page"));
        SharedPreferences.Editor changes=null;
        int unread=0;
        for(int i=0;i<orders.length();i++){
            JSONObject request=orders.optJSONObject(i);
            if(request==null || request.optBoolean("orderOnly") || !request.isNull("chosen")
                    || !request.isNull("collected"))continue;
            // Request keys are unique across accounts and stable across list reordering.
            String id=request.optString("key");
            JSONArray quotes=request.optJSONArray("quotes");
            if(id.isEmpty() || quotes==null)continue;
            boolean visible=list || (detail && i==desk.optInt("current",-1));
            for(int j=0;j<quotes.length();j++){
                JSONObject quote=quotes.optJSONObject(j);
                if(quote==null)continue;
                // Opening a chat assigns a thread ID to an existing quote. It
                // must not make that seller's reply look new a second time.
                String response=quote.optString("seller",quote.optString("thread","slot"+j));
                String key="seenReply."+id+"."+response;
                if(preferences.getBoolean(key,false))continue;
                if(visible){
                    if(changes==null)changes=preferences.edit();
                    changes.putBoolean(key,true);
                }else unread++;
            }
        }
        if(changes!=null)changes.apply();
        return unread;
    }
}
