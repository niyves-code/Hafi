import SwiftUI
import PhotosUI
import AVFoundation
@testable import HafiLegacy

extension MediaService {
    static func remove(_ files:[String]){
        for file in files {
            let base=URL.applicationSupportDirectory
            let folder=file.hasSuffix(".jpg") ? base.appending(path:"Photos"):base
            try? FileManager.default.removeItem(at:folder.appending(path:file))
        }
    }
    static func artwork(_ name:String)->UIImage {
        let landscape=name.hasSuffix("landscape")
        let size=CGSize(width:landscape ? 900:300,height:300)
        let format=UIGraphicsImageRendererFormat();format.scale=1
        return UIGraphicsImageRenderer(size:size,format:format).image{ctx in
            let c=ctx.cgContext
            func fill(_ hex:Int){c.setFillColor(red:CGFloat(hex>>16)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1)}
            func oval(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ color:Int){fill(color);c.fillEllipse(in:CGRect(x:x,y:y,width:w,height:h))}
            fill(landscape ? 0x9ee1d3:0x066757);c.fill(CGRect(origin:.zero,size:size))
            if landscape {
                oval(name.contains("user") ? 620:180,36,116,116,0xffdf94)
                oval(-230,75,810,460,0x57b5a1);oval(180,104,1100,590,0x228977)
                oval(-170,156,740,320,0x086154);oval(344,215,890,340,0x094943)
            }else if name=="seed-store" {
                UIImage(systemName:"storefront.fill")?.withTintColor(.white,renderingMode:.alwaysOriginal).draw(in:CGRect(x:55,y:65,width:190,height:170))
            }else{
                fill(0xffd890);c.fill(CGRect(origin:.zero,size:size))
                oval(74,32,152,155,0x2d2026);oval(22,200,256,238,0x07594f)
                fill(0x7c3e2e);c.fill(CGRect(x:121,y:143,width:58,height:83))
                oval(85,71,130,121,0x98523b);oval(94,49,105,47,0x2d2026)
                for x in [119,174]{oval(x,119,9,10,0x211d26)}
                oval(133,150,36,15,0xffeee2);oval(128,142,46,13,0x98523b)
            }
        }
    }
    static func crop(_ image:UIImage,banner:Bool,x:Double,y:Double,zoom:Double)->UIImage {
        let w=CGFloat(banner ? 1200:512),h=banner ? w/ratio:w
        let scale=max(w/image.size.width,h/image.size.height)*zoom
        let iw=image.size.width*scale,ih=image.size.height*scale
        let format=UIGraphicsImageRendererFormat();format.scale=1
        return UIGraphicsImageRenderer(size:CGSize(width:w,height:h),format:format).image{_ in
            image.draw(in:CGRect(x:(w-iw)*x,y:(h-ih)*y,width:iw,height:ih))
        }
    }
}
struct Portrait:View {
    let photo:Attachment?
    let initials:String
    var size:CGFloat=38
    var body:some View {
        ZStack {
            Color.hafi
            if let image=photo?.image {Image(uiImage:image).resizable().scaledToFill()}
            else{Text(initials).font(.system(size:size*0.36,weight:.semibold)).foregroundStyle(.white)}
        }.frame(width:size,height:size).clipShape(Circle())
    }
}
struct ProfileHeader:View {
    let banner:Attachment?
    let photo:Attachment?
    let initials:String
    var body:some View {
        ZStack(alignment:.bottomLeading){
            Color.hafi.opacity(0.18).aspectRatio(3,contentMode:.fit).overlay{
                if let image=banner?.image{Image(uiImage:image).resizable().scaledToFill()}
            }.clipShape(RoundedRectangle(cornerRadius:16)).padding(.bottom,32)
            Portrait(photo:photo,initials:initials,size:84).overlay(Circle().stroke(Color(uiColor:.secondarySystemGroupedBackground),lineWidth:4)).padding(.leading,16)
        }.accessibilityHidden(true)
    }
}
struct ImageEditor:View {
    let title:String
    @Binding var photo:Attachment?
    var wide=false
    @State private var choose=false
    @State private var library=false
    @State private var camera=false
    @State private var item:PhotosPickerItem?
    @State private var source:UIImage?
    @State private var issue=""
    @State private var x=0.5
    @State private var y=0.5
    @State private var zoom=1.0
    var body:some View {
        Button {choose=true} label:{Label(title,systemImage:wide ? "photo.on.rectangle":"person.crop.circle")}
        .confirmationDialog(title,isPresented:$choose,titleVisibility:.visible){
            Button("Photo library"){library=true}
            Button("Camera",systemImage:"camera"){
                guard UIImagePickerController.isSourceTypeAvailable(.camera) else{issue="Camera unavailable. Choose a saved photo.";return}
                AVCaptureDevice.requestAccess(for:.video){ok in DispatchQueue.main.async {
                    if ok {camera=true}else{issue="Allow camera access in Settings."}
                }}
            }
            if photo != nil {Button("Remove",systemImage:"trash",role:.destructive){photo=nil}}
        }
        .photosPicker(isPresented:$library,selection:$item,matching:.images)
        .onChange(of:item){_,selection in
            guard let selection else{return}
            Task {
                defer{item=nil}
                guard let data=try? await selection.loadTransferable(type:Data.self),let image=UIImage(data:data) else{issue="Could not read this image.";return}
                source=image
            }
        }
        .fullScreenCover(isPresented:$camera){NativeCamera{image in camera=false;source=image}}
        .sheet(isPresented:Binding(get:{source != nil && !camera},set:{if !$0{source=nil}})){
            if let source {
                NavigationStack {
                    Form {
                        Image(uiImage:MediaService.crop(source,banner:wide,x:x,y:y,zoom:zoom)).resizable().scaledToFit()
                        Section("Zoom"){Slider(value:$zoom,in:1...3)}
                        Section("Position"){
                            Slider(value:$x).accessibilityLabel("Horizontal")
                            Slider(value:$y).accessibilityLabel("Vertical")
                        }
                    }.navigationTitle(wide ? "Crop banner":"Crop square").toolbar{
                        ToolbarItem(placement:.cancellationAction){Button("Cancel"){self.source=nil}}
                        ToolbarItem(placement:.confirmationAction){Button("Use photo"){
                            do{photo=try Attachment.save(MediaService.crop(source,banner:wide,x:x,y:y,zoom:zoom))}
                            catch{issue="Could not save the image."}
                            self.source=nil
                        }}
                    }.onAppear{x=0.5;y=0.5;zoom=1}
                }
            }
        }.alert(issue,isPresented:Binding(get:{!issue.isEmpty},set:{if !$0{issue=""}})){Button("OK"){}}
    }
}
