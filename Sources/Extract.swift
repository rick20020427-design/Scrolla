import SwiftUI
import Vision

func assembled(_ shots:[Shot],top:Int,rows:Int)throws->CGImage {
    guard let w=shots.first?.image.width,rows>0,w*rows<=90_000_000,rows<=65000,
          let c=canvas(w,rows) else{throw SaveError.failed}
    var y=0
    for shot in shots {
        let im=shot.image
        if y>=top+rows {break}
        if y+im.height>top {c.draw(im,in:CGRect(x:0,y:top+rows-y-im.height,width:w,height:im.height))}
        y+=im.height
    }
    guard let result=c.makeImage() else{throw SaveError.failed}
    return result
}

// Overlapping tiles keep thin strips and long pages legible to Vision. Only the
// tile containing the centre of a bounding box owns the corresponding text.
func extractText(_ shots:[Shot])throws->String {
    var result=[String]()
    let height=shots.reduce(0){$0+$1.image.height}
    for start in stride(from:0,to:height,by:1800){
        try autoreleasepool {
            let top=max(0,start-160),rows=min(height,start+1960)-top
            let image=try assembled(shots,top:top,rows:rows)
            let job=VNRecognizeTextRequest()
            job.recognitionLevel = .accurate
            job.recognitionLanguages=["zh-Hans","en-US"]
            job.usesLanguageCorrection=false
            try VNImageRequestHandler(cgImage:image).perform([job])
            let found=(job.results ?? []).filter {
                let y=CGFloat(top)+(1-$0.boundingBox.midY)*CGFloat(rows)
                return y>=CGFloat(start) && y<CGFloat(start+1800)
            }.sorted{$0.boundingBox.midY>$1.boundingBox.midY}
            var line=[VNRecognizedTextObservation]()
            func flush(){
                let fields=line.sorted{$0.boundingBox.minX<$1.boundingBox.minX}.compactMap{$0.topCandidates(1).first?.string}
                if !fields.isEmpty {result.append(fields.joined(separator:"\t"))}
                line=[]
            }
            for item in found {
                if let ref=line.first,abs(item.boundingBox.midY-ref.boundingBox.midY)>min(ref.boundingBox.height,item.boundingBox.height)*0.5 {flush()}
                line.append(item)
            }
            flush()
        }
    }
    return result.joined(separator:"\n")
}

extension Session {
    var selectedShots:[Shot] {mode == .deck ? [pages[index]] : pages}
    func copyCapture(){
        let shots=selectedShots
        busy=true;activity="正在复制…"
        Task { @MainActor in
            defer {busy=false}
            do {
                let bitmap=try await Task.detached {
                    try assembled(shots,top:0,rows:shots.reduce(0){$0+$1.image.height})
                }.value
                let image=NSImage(cgImage:bitmap,size:NSSize(width:bitmap.width,height:bitmap.height))
                NSPasteboard.general.clearContents()
                guard NSPasteboard.general.writeObjects([image]) else {throw SaveError.failed}
                notice="图片已复制"
                Task { @MainActor in try? await Task.sleep(nanoseconds:1_600_000_000); self.notice="" }
            }catch{self.error="无法复制图片。超长截图请使用分页 PDF。"}
        }
    }
    func recognize(){
        let shots=selectedShots
        busy=true;activity="正在本机识别文字…"
        Task { @MainActor in
            defer {busy=false}
            do{
                let str=try await Task.detached {try extractText(shots)}.value
                if str.isEmpty {error="没有识别到文字，请尝试更清晰的截图。"}
                else {textResult=str}
            }catch{self.error=error.localizedDescription}
        }
    }
}

struct TextSheet:View {
    @ObservedObject var s:Session
    @State var draft:String
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack{
                Label("提取文字",systemImage:"text.viewfinder").font(.title2.bold())
                Spacer()
                Button("关闭"){s.textResult=nil}.keyboardShortcut(.cancelAction)
                Button("复制全部"){
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(draft,forType:.string)
                    s.textResult=nil
                }.buttonStyle(Action()).disabled(draft.isEmpty)
            }
            TextEditor(text:$draft).font(.system(size:14,design:.monospaced)).padding(12).panel()
            Text("仅在本机识别。复制前可编辑，请核对数字和表格顺序。").foregroundStyle(muted)
        }.padding(24).frame(width:680,height:490).background(base)
    }
}
