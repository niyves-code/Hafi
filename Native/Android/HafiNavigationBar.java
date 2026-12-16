package bi.hafi.nativepreview;

import android.animation.ArgbEvaluator;
import android.animation.ValueAnimator;
import android.content.Context;
import android.content.res.ColorStateList;
import android.content.res.Configuration;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.util.TypedValue;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.animation.PathInterpolator;
import android.widget.LinearLayout;
import org.json.JSONArray;

/** Five persistent Android tabs. The activity replaces only the content above them. */
final class HafiNavigationBar extends LinearLayout {
    static final class Colors {
        final int surface, divider, selected, neutral, pill, accent, ripple, badge, onBadge;
        Colors(boolean dark) {
            surface = dark ? 0xff12221f : 0xfffcfdfa;
            divider = dark ? 0xff30433e : 0xffdbe4df;
            selected = dark ? 0xffdef785 : 0xff075346;
            neutral = dark ? 0xffb4bebb : 0xff606966;
            pill = 0xffdef785;
            accent = 0xff0a453b;
            ripple = dark ? 0x45d0efaa : 0x33075244;
            badge = dark ? 0xffffb4a9 : 0xffbc3429;
            onBadge = dark ? 0xff641408 : 0xffffffff;
        }
    }

    interface Listener { void select(int index, boolean again); }
    private static final int COUNT = 5;
    private String initials="",photoFile="";
    private Bitmap photo;
    private final Rect crop=new Rect();
    private final RectF avatarBounds=new RectF(1,1,23,23);
    private final Tab[] tabs = new Tab[COUNT];
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final ArgbEvaluator blend = new ArgbEvaluator();
    private Colors colors;
    private int selected = -1;
    private float position;
    private ValueAnimator animation;

    HafiNavigationBar(Context context, Listener listener) {
        super(context);
        setOrientation(HORIZONTAL);
        setWillNotDraw(false);
        setPadding(dp(4),0,dp(4),0);
        for (int i=0; i<COUNT; i++) {
            final int slot=i;
            Tab tab=tabs[i]=new Tab(context,i);
            addView(tab,new LayoutParams(0,dp(78),1));
            tab.setOnClickListener(v->{
                v.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
                listener.select(slot,slot==selected);
            });
        }
        applyTheme();
    }

    static boolean night(Context context) {
        return (context.getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK)
            == Configuration.UI_MODE_NIGHT_YES;
    }

    private int dp(float value) { return Math.round(value*getResources().getDisplayMetrics().density); }

    void applyTheme() {
        colors=new Colors(night(getContext()));
        setBackgroundColor(colors.surface);
        for (Tab tab:tabs) {
            GradientDrawable mask=new GradientDrawable();
            mask.setColor(Color.WHITE);
            mask.setCornerRadius(dp(24));
            tab.setBackground(new RippleDrawable(ColorStateList.valueOf(colors.ripple),null,
                new android.graphics.drawable.InsetDrawable(mask,dp(2),dp(5),dp(2),dp(5))));
            tab.invalidate();
        }
        invalidate();
    }

    static String count(int number) {
        return number<=0 ? "" : number>99 ? "99+" : Integer.toString(number);
    }

    void setProfile(String letters,String file) {
        initials=letters;
        if(file.equals(photoFile))return;
        photoFile=file;
        photo=null;
        if(file.isEmpty() || file.contains("/"))return;
        BitmapFactory.Options options=new BitmapFactory.Options();
        options.inSampleSize=4;
        photo=BitmapFactory.decodeFile(getContext().getFileStreamPath(file).getPath(),options);
        if(photo!=null){
            int size=Math.min(photo.getWidth(),photo.getHeight());
            int left=(photo.getWidth()-size)/2,top=(photo.getHeight()-size)/2;
            crop.set(left,top,left+size,top+size);
        }
    }

    void update(JSONArray labels,int next,int responses,int chats,boolean english) {
        for(int i=0;i<COUNT;i++) {
            Tab tab=tabs[i];
            tab.label=labels.optString(i);
            int number=i==1 ? responses : i==4 ? chats : 0;
            tab.badge=count(number);
            String suffix=i==1 ? (english?" new responses":" nouvelles réponses")
                               : (english?" unread chat messages":" messages non lus");
            tab.setContentDescription(tab.label+(number>0 ? ", "+number+suffix : ""));
            tab.setSelected(i==next);
            tab.invalidate();
        }
        if (next==selected) return;
        if (animation!=null) animation.cancel();
        boolean animate=selected>=0 && isLaidOut() && ValueAnimator.areAnimatorsEnabled();
        selected=next;
        if (!animate) {
            position=next;
            for (Tab tab:tabs) tab.progress=tab.index==next ? 1 : 0;
            invalidate();
            return;
        }
        final float from=position;
        final float[] previous=new float[COUNT];
        for (Tab tab:tabs) previous[tab.index]=tab.progress;
        animation=ValueAnimator.ofFloat(0,1);
        animation.setDuration(270);
        animation.setInterpolator(new PathInterpolator(.2f,0,0,1));
        animation.addUpdateListener(a->{
            float t=(float)a.getAnimatedValue();
            position=from+(next-from)*t;
            for (Tab tab:tabs) {
                float start=previous[tab.index];
                tab.progress=start+((tab.index==next ? 1 : 0)-start)*t;
                tab.invalidate();
            }
            invalidate();
        });
        animation.start();
    }

    @Override protected void onDetachedFromWindow() {
        if (animation!=null) animation.end();
        super.onDetachedFromWindow();
    }

    @Override protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        paint.setColor(colors.divider);
        canvas.drawRect(0,0,getWidth(),Math.max(1,dp(.6f)),paint);
        if (selected<0) return;
        float center=tabs[0].getX()+tabs[0].getWidth()/2f+
            position*(tabs[COUNT-1].getX()-tabs[0].getX())/(COUNT-1);
        float half=Math.min(dp(32),tabs[0].getWidth()/2f-dp(3));
        paint.setColor(colors.pill);
        canvas.drawRoundRect(center-half,dp(10),center+half,dp(42),dp(16),dp(16),paint);
    }

    @Override public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info) {
        super.onInitializeAccessibilityNodeInfo(info);
        info.setCollectionInfo(AccessibilityNodeInfo.CollectionInfo.obtain(1,COUNT,false,
            AccessibilityNodeInfo.CollectionInfo.SELECTION_MODE_SINGLE));
    }

    private final class Tab extends View {
        final int index;
        final Paint ink=new Paint(Paint.ANTI_ALIAS_FLAG);
        final Path path=new Path();
        final Typeface regular=Typeface.create("sans-serif",Typeface.NORMAL);
        final Typeface bold=Typeface.create("sans-serif",Typeface.BOLD);
        String label="",badge="";
        float progress;

        Tab(Context context,int index) {
            super(context);
            this.index=index;
            setFocusable(true);
            setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_YES);
            setMinimumWidth(dp(48));
            ink.setTextAlign(Paint.Align.CENTER);
            ink.setStrokeJoin(Paint.Join.ROUND);
            ink.setStrokeCap(Paint.Cap.ROUND);
        }

        @Override public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(info);
            info.setClassName("android.app.ActionBar$Tab");
            info.setCollectionItemInfo(AccessibilityNodeInfo.CollectionItemInfo.obtain(0,1,index,1,false,isSelected()));
        }

        @Override protected void onDraw(Canvas c) {
            float x=getWidth()/2f;
            float scale=getResources().getDisplayMetrics().density;
            c.save();
            c.translate(x,dp(26));
            c.scale(scale,scale);
            c.translate(-12,-12);
            if(index==3 && photo!=null){
                path.rewind();
                path.addOval(avatarBounds,Path.Direction.CW);
                c.clipPath(path);
                ink.setAlpha(255);
                ink.setFilterBitmap(true);
                c.drawBitmap(photo,crop,avatarBounds,ink);
            }else{
                if (progress<1) icon(c,false,1-progress);
                if (progress>0) icon(c,true,progress);
            }
            c.restore();

            ink.setStyle(Paint.Style.FILL);
            ink.setColor((int)blend.evaluate(progress,colors.neutral,colors.selected));
            ink.setTypeface(isSelected()?bold:regular);
            float textSize=TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP,12,getResources().getDisplayMetrics());
            ink.setTextSize(Math.min(dp(18),textSize));
            float width=ink.measureText(label);
            if (width>getWidth()-dp(4)) ink.setTextSize(ink.getTextSize()*(getWidth()-dp(4))/width);
            c.drawText(label,x,dp(57)-(ink.ascent()+ink.descent())/2,ink);

            if (badge.isEmpty()) return;
            ink.setTypeface(bold);
            ink.setTextSize(dp(10.5f));
            float half=Math.max(dp(8.5f),(ink.measureText(badge)+dp(8))/2);
            float bx=Math.min(x+dp(17),getWidth()-half-dp(2));
            ink.setColor(colors.surface);
            c.drawRoundRect(bx-half-dp(1),dp(5),bx+half+dp(1),dp(24),dp(10),dp(10),ink);
            ink.setColor(colors.badge);
            c.drawRoundRect(bx-half,dp(6),bx+half,dp(23),dp(9),dp(9),ink);
            ink.setColor(colors.onBadge);
            c.drawText(badge,bx,dp(14.5f)-(ink.ascent()+ink.descent())/2,ink);
        }

        // Draw on a 24dp grid. Cutouts stay legible on the active indicator.
        private void icon(Canvas c,boolean filled,float alpha) {
            int primary=filled?colors.accent:colors.neutral;
            int detail=filled?colors.pill:primary;
            ink.setColor(primary);
            ink.setAlpha(Math.round(alpha*255));
            ink.setStrokeWidth(1.85f);
            ink.setStyle(filled?Paint.Style.FILL:Paint.Style.STROKE);
            path.rewind();
            switch(index) {
                case 0: // Ask
                    path.moveTo(6,3);path.lineTo(18,3);path.quadTo(22,3,22,7);
                    path.lineTo(22,15);path.quadTo(22,19,18,19);
                    path.lineTo(10,19);path.lineTo(4,22);path.lineTo(4,18.5f);
                    path.quadTo(2,17.5f,2,15);path.lineTo(2,7);path.quadTo(2,3,6,3);path.close();
                    c.drawPath(path,ink);
                    ink.setColor(detail);ink.setAlpha(Math.round(alpha*255));
                    c.drawLine(8.5f,11,15.5f,11,ink);c.drawLine(12,7.5f,12,14.5f,ink);
                    break;
                case 1: // Requests
                    c.drawRoundRect(2,3.5f,22,20.5f,3.5f,3.5f,ink);
                    ink.setStyle(Paint.Style.FILL);ink.setColor(detail);ink.setAlpha(Math.round(alpha*255));
                    for (int y=8;y<=16;y+=4) {
                        c.drawCircle(6.5f,y,1,ink);c.drawLine(10,y,17.5f,y,ink);
                    }
                    break;
                case 2: // Shop
                    if(filled) c.drawRoundRect(3,10,21,22,2,2,ink);
                    else {
                        path.moveTo(4,12);path.lineTo(4,21);path.lineTo(20,21);path.lineTo(20,12);
                        c.drawPath(path,ink);path.rewind();
                    }
                    path.moveTo(2,9);path.lineTo(4.5f,3);path.lineTo(19.5f,3);path.lineTo(22,9);
                    for(int i=0;i<3;i++) {
                        float x=22-i*20f/3;
                        path.cubicTo(x,13,x-20f/3,13,x-20f/3,9);
                    }
                    path.close();
                    if (filled) {
                        ink.setStyle(Paint.Style.STROKE);ink.setColor(detail);ink.setAlpha(Math.round(alpha*255));
                        c.drawPath(path,ink);
                        ink.setStyle(Paint.Style.FILL);ink.setColor(primary);ink.setAlpha(Math.round(alpha*255));
                    }
                    c.drawPath(path,ink);
                    ink.setColor(detail);ink.setAlpha(Math.round(alpha*255));
                    c.drawRect(9.5f,15,14.5f,filled?22:21,ink);
                    break;
                case 3: // Profile
                    if(initials.isEmpty()){
                        c.drawCircle(12,7.5f,4,ink);
                        path.moveTo(3.5f,21);
                        path.cubicTo(3.5f,12,20.5f,12,20.5f,21);
                        if(filled)path.close();
                        c.drawPath(path,ink);
                    }else{
                        ink.setStrokeWidth(1.6f);
                        c.drawCircle(12,12,10.5f,ink);
                        ink.setStyle(Paint.Style.FILL);
                        ink.setColor(detail);ink.setAlpha(Math.round(alpha*255));
                        ink.setTypeface(bold);
                        ink.setTextSize(initials.length()==1 ? 12 : 9.5f);
                        float width=ink.measureText(initials);
                        if(width>16)ink.setTextSize(ink.getTextSize()*16/width);
                        c.drawText(initials,12,12-(ink.ascent()+ink.descent())/2,ink);
                    }
                    break;
                default: // More
                    c.drawCircle(12,12,9.6f,ink);
                    ink.setStyle(Paint.Style.FILL);ink.setColor(detail);ink.setAlpha(Math.round(alpha*255));
                    for(int x=7;x<=17;x+=5)c.drawCircle(x,12,1.35f,ink);
            }
        }
    }
}
