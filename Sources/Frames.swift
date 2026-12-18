import ScreenCaptureKit
import VideoToolbox
import AppKit

/// A bounded mailbox decouples ScreenCaptureKit's display cadence from matching.
/// Never retain a screen surface in the queue. Only the selected pixels survive.
final class ScrollFrames:NSObject, SCStreamOutput, SCStreamDelegate {
    private let lock=NSLock()
    private var pending=[CGImage]()
    private var failure:Error?
    private var suspended=false
    private let crop:CGRect?
    private var stream:SCStream?
    private let queue=DispatchQueue(label:"local.scrolla.frames",qos:.userInitiated)
    init(crop:CGRect?){self.crop=crop}
    func begin(_ filter:SCContentFilter,_ config:SCStreamConfiguration) async throws {
        config.minimumFrameInterval=CMTime(value:1,timescale:30)
        config.queueDepth=4
        config.pixelFormat=kCVPixelFormatType_32BGRA
        config.showsCursor=false
        config.capturesAudio=false
        let source=SCStream(filter:filter,configuration:config,delegate:self)
        try source.addStreamOutput(self,type:.screen,sampleHandlerQueue:queue)
        try await source.startCapture()
        stream=source
    }
    func stop() {
        pause(true)
        if let source=stream {
            stream=nil
            Task {try? await source.stopCapture();try? source.removeStreamOutput(self,type:.screen)}
        }
    }
    func pause(_ flag:Bool){
        lock.withLock { suspended=flag; if flag {pending.removeAll()} }
    }
    func next() throws ->CGImage? {
        try lock.withLock {
            if let failure {throw failure}
            return pending.isEmpty ? nil : pending.removeFirst()
        }
    }
    func stream(_ stream:SCStream,didStopWithError error:Error){lock.withLock {failure=error}}
    func stream(_ stream:SCStream,didOutputSampleBuffer sample:CMSampleBuffer,of type:SCStreamOutputType) {
        guard type == .screen,sample.isValid,
              !lock.withLock({suspended}),
              let metadata=CMSampleBufferGetSampleAttachmentsArray(sample,createIfNecessary:false) as? [[SCStreamFrameInfo:Any]],
              let status=metadata.first?[.status] as? Int,status==SCFrameStatus.complete.rawValue,
              let pixel=sample.imageBuffer else{return}
        autoreleasepool {
            var image:CGImage?
            guard VTCreateCGImageFromCVPixelBuffer(pixel,options:nil,imageOut:&image)==noErr,let image,
                  let copy=stripRegion(image,crop ?? CGRect(x:0,y:0,width:image.width,height:image.height)) else{return}
            lock.withLock {
                guard !suspended else{return}
                if pending.count>=3 {pending.removeFirst()}
                pending.append(copy)
            }
        }
    }
}
