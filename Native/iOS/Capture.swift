import SwiftUI
import Speech
import AVFoundation
import CoreLocation
import PhotosUI
@testable import HafiLegacy

final class AskCapture:NSObject,ObservableObject,CLLocationManagerDelegate {
    @Published var message=""
    @Published var listening=false
    private let engine=AVAudioEngine(), gps=CLLocationManager()
    private var audio:SFSpeechAudioBufferRecognitionRequest?
    private var task:SFSpeechRecognitionTask?
    private var session=UUID()
    private var position:((String)->Void)?
    private var timeout:DispatchWorkItem?
    func locate(_ completion:@escaping(String)->Void){
        message="Finding your location…"
        position=completion
        gps.delegate=self
        gps.desiredAccuracy=kCLLocationAccuracyHundredMeters
        if gps.authorizationStatus == .notDetermined {gps.requestWhenInUseAuthorization()}
        else {requestPosition()}
    }
    func locationManagerDidChangeAuthorization(_ manager:CLLocationManager) {requestPosition()}
    private func requestPosition(){
        guard position != nil else{return}
        switch gps.authorizationStatus {
        case .authorizedAlways,.authorizedWhenInUse:
            gps.requestLocation()
            timeout?.cancel()
            let work=DispatchWorkItem{[weak self] in self?.finishLocation(nil)}
            timeout=work
            DispatchQueue.main.asyncAfter(deadline:.now()+12,execute:work)
        case .denied,.restricted:
            finishLocation(nil)
            message="Location access denied. Type an address or enable Location in Settings."
        default:break
        }
    }
    func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]) {
        guard let coord=locations.last?.coordinate else{finishLocation(nil);return}
        finishLocation(AIService.coarseArea(coord.latitude, coord.longitude))
    }
    func locationManager(_ manager:CLLocationManager,didFailWithError error:Error){finishLocation(nil)}
    private func finishLocation(_ value:String?){
        guard let position else{return}
        self.position=nil;timeout?.cancel()
        message=value == nil ? "Location unavailable. Type an address instead.":""
        if let value {position(value)}
    }
    func stop(){
        session=UUID()
        if audio != nil {
            engine.stop()
            engine.inputNode.removeTap(onBus:0)
            audio?.endAudio()
            try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
        }
        task?.cancel();task=nil;audio=nil;listening=false
    }
    func cancel(){stop();position=nil;timeout?.cancel()}
    func dictate(_ language:Int,update:@escaping(String)->Void) {
        if listening {stop();return}
        let id=UUID();session=id
        message=""
        guard let recognizer=SFSpeechRecognizer(locale:Locale(identifier:AIService.locales[language])),
              recognizer.locale.language.languageCode?.identifier == AIService.locales[language].prefix(2).description else {
            message="This device has no speech support for that language. Type your Ask instead.";return
        }
        SFSpeechRecognizer.requestAuthorization {status in
            DispatchQueue.main.async {
                guard self.session==id else{return}
                guard status == .authorized else {self.message="Speech recognition denied. Enable it in Settings or type your Ask.";return}
                AVAudioApplication.requestRecordPermission {allowed in
                    DispatchQueue.main.async {
                        guard self.session==id else{return}
                        guard allowed else{self.message="Microphone access denied. Enable it in Settings or type your Ask.";return}
                        guard recognizer.isAvailable else{self.message="Speech unavailable. Type your Ask instead.";return}
                        guard recognizer.supportsOnDeviceRecognition else {
                            self.message = "Offline speech unavailable for this language. Type your Ask instead."
                            return
                        }
                        do {
                            let sound=AVAudioSession.sharedInstance()
                            try sound.setCategory(.record,mode:.measurement)
                            try sound.setActive(true)
                            let node=self.engine.inputNode, format=node.outputFormat(forBus:0)
                            guard format.sampleRate>0,format.channelCount>0 else {
                                try? sound.setActive(false)
                                self.message="No microphone available. Type your Ask instead.";return
                            }
                            let req=SFSpeechAudioBufferRecognitionRequest()
                            req.requiresOnDeviceRecognition = true
                            req.shouldReportPartialResults=true
                            self.audio=req
                            node.installTap(onBus:0,bufferSize:1024,format:format){buf,_ in req.append(buf)}
                            self.engine.prepare()
                            try self.engine.start()
                            self.listening=true
                            self.task=recognizer.recognitionTask(with:req){result,error in
                                DispatchQueue.main.async {
                                    guard self.session==id else{return}
                                    if let result {update(result.bestTranscription.formattedString)}
                                    if error != nil {self.message="Speech interrupted. Check the text or type your Ask."}
                                    if error != nil || result?.isFinal==true {self.stop()}
                                }
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self = self] in
                                if let self, self.session == id { self.stop() }
                            }
                        } catch {self.stop();self.message="Microphone unavailable. Type your Ask instead."}
                    }
                }
            }
        }
    }
}

extension Attachment {
    private static var folder:URL {URL.applicationSupportDirectory.appending(path:"Photos")}
    var image:UIImage? {file.hasPrefix("seed-") ? MediaService.artwork(file):UIImage(contentsOfFile:Self.folder.appending(path:file).path)}
    static func save(_ image:UIImage,name:String="") throws ->Attachment {
        let factor=min(1,1200/max(image.size.width,image.size.height))
        let size=CGSize(width:image.size.width*factor,height:image.size.height*factor)
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let reduced=UIGraphicsImageRenderer(size:size,format:format).image{_ in image.draw(in:CGRect(origin:.zero,size:size))}
        guard let data=reduced.jpegData(compressionQuality:0.77),let cg=reduced.cgImage else{throw CocoaError(.fileWriteUnknown)}
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let file=UUID().uuidString+".jpg"
        try data.write(to:folder.appending(path:file),options:.atomic)
        var rgba=[UInt8](repeating:0,count:4)
        rgba.withUnsafeMutableBytes { bytes in
            let ctx=CGContext(data:bytes.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.interpolationQuality = .high
            ctx?.draw(cg,in:CGRect(x:0,y:0,width:1,height:1))
        }
        return AIService.photo(file: file, name: name, red: Int(rgba[0]), green: Int(rgba[1]), blue: Int(rgba[2]))
    }
}
struct NativeCamera:UIViewControllerRepresentable {
    var finish:(UIImage?)->Void
    class Coordinator:NSObject,UINavigationControllerDelegate,UIImagePickerControllerDelegate {
        let owner:NativeCamera
        init(_ owner:NativeCamera){self.owner=owner}
        func imagePickerControllerDidCancel(_ picker:UIImagePickerController){owner.finish(nil)}
        func imagePickerController(_ picker:UIImagePickerController,didFinishPickingMediaWithInfo info:[UIImagePickerController.InfoKey:Any]){
            owner.finish(info[.originalImage] as? UIImage)
        }
    }
    func makeCoordinator()->Coordinator {Coordinator(self)}
    func makeUIViewController(context:Context)->UIImagePickerController {
        let picker=UIImagePickerController();picker.sourceType = .camera;picker.delegate=context.coordinator;return picker
    }
    func updateUIViewController(_ uiViewController:UIImagePickerController,context:Context){}
}

private struct PickedPhoto: Transferable {
    let data: Data
    let name: String
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            try PickedPhoto(data: Data(contentsOf: file.file), name: file.file.lastPathComponent)
        }
    }
}

struct Pictures:View {
    @Binding var photos:[Attachment]
    var limit=5
    @State private var selection=[PhotosPickerItem]()
    @State private var camera=false
    @State private var issue=""
    @State private var loading=false
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            if !photos.isEmpty {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(photos,id:\.file){p in
                            ZStack(alignment:.topTrailing){
                                Thumbnail(p:p)
                                Button {photos.removeAll{$0.file==p.file}} label:{
                                    Image(systemName:"xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white,.black.opacity(0.7)).font(.title3).padding(4)
                                }.accessibilityLabel("Remove photo")
                            }
                        }
                    }
                }
            }
            if photos.count<limit {
                HStack(spacing:14) {
                    PhotosPicker(selection:$selection,maxSelectionCount:limit-photos.count,matching:.images){
                        Label(limit==1 ? "Photo":"Photos \(photos.count)/5",systemImage:"photo.on.rectangle")
                    }
                    Button {
                        guard UIImagePickerController.isSourceTypeAvailable(.camera) else{issue="Camera unavailable here. Choose a saved photo.";return}
                        AVCaptureDevice.requestAccess(for:.video){ok in DispatchQueue.main.async {
                            if ok {camera=true} else {issue="Camera access denied. Choose a photo or enable Camera in Settings."}
                        }}
                    } label:{Label("Camera",systemImage:"camera")}
                    if loading {ProgressView()}
                }.disabled(loading)
            }
            if !issue.isEmpty {Text(issue).font(.footnote).foregroundStyle(.orange)}
        }.buttonStyle(.borderless).font(.subheadline.weight(.medium))
        .onChange(of:selection){_,items in
            guard !items.isEmpty else{return}
            loading=true;issue=""
            Task {
                defer {loading=false;selection=[]}
                for item in items.prefix(limit-photos.count) {
                        if let picked = try? await item.loadTransferable(type: PickedPhoto.self),
                            let image = UIImage(data: picked.data),
                            let p = try? Attachment.save(image, name: picked.name),
                            photos.count < limit
                        {
                            photos.append(p)
                        } else {
                            issue = "Couldn’t load a photo. Please choose another."
                        }
                }
            }
        }
        .fullScreenCover(isPresented:$camera){NativeCamera{image in
            camera=false
            if let image,photos.count<limit {
                if let p=try? Attachment.save(image){photos.append(p);issue=""} else {issue="Couldn’t save this photo."}
            }
        }.ignoresSafeArea()}
    }
}
struct Thumbnail:View {
    let p:Attachment
    var body:some View {
        if let image=p.image {Image(uiImage:image).resizable().scaledToFill().frame(width:78,height:78).clipShape(RoundedRectangle(cornerRadius:15))}
    }
}
