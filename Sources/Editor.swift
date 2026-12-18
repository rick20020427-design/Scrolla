import SwiftUI
import CoreText

private enum Tool: String, CaseIterable {
    case cover = "遮挡", box = "方框", arrow = "箭头", marker = "高亮", text = "文字"
    var icon:String {
        switch self {
        case .cover: return "rectangle.fill"
        case .box: return "rectangle"
        case .arrow: return "arrow.up.right"
        case .marker: return "highlighter"
        case .text: return "textformat"
        }
    }
}

// The editor and the export compositor share one coordinate system, in original
// image pixels measured from the top left of the assembled capture.
private struct Stroke {
    let tool:Tool, start:CGPoint, width:CGFloat, label:String
    var end:CGPoint
    var rect:CGRect {
        CGRect(x:min(start.x,end.x), y:min(start.y,end.y),
               width:abs(end.x-start.x), height:abs(end.y-start.y)).integral
    }
    var isValid:Bool {
        switch tool {
        case .text: return !label.isEmpty
        case .arrow: return hypot(start.x-end.x,start.y-end.y)>width*2
        default: return rect.width>1 && rect.height>1
        }
    }
    var extent:CGRect {
        switch tool {
        case .text:
            return CGRect(x:end.x,y:end.y,width:width*7*CGFloat(label.utf16.count+1),height:width*10)
        case .box: return rect.insetBy(dx:-width,dy:-width)
        case .arrow: return rect.insetBy(dx:-width*6,dy:-width*6)
        case .cover, .marker: return rect
        }
    }
    func draw(_ c:CGContext) {
        let red=CGColor(red:0.90,green:0.14,blue:0.19,alpha:1)
        c.saveGState()
        defer { c.restoreGState() }
        c.setFillColor(red); c.setStrokeColor(red)
        c.setLineWidth(width); c.setLineCap(.round); c.setLineJoin(.round)
        switch tool {
        case .cover:
            c.setShouldAntialias(false)
            c.setBlendMode(.copy)
            c.setFillColor(CGColor(gray:0,alpha:1)); c.fill(rect)
        case .marker:
            c.setFillColor(CGColor(red:1,green:0.82,blue:0,alpha:0.48)); c.fill(rect)
        case .box:
            c.stroke(rect)
        case .arrow:
            let angle=atan2(end.y-start.y,end.x-start.x)
            let length=min(5*width,0.55*hypot(end.x-start.x,end.y-start.y))
            c.move(to:start); c.addLine(to:end)
            for a in [angle+0.52,angle-0.52] {
                c.move(to:end)
                c.addLine(to:CGPoint(x:end.x-length*cos(a),y:end.y-length*sin(a)))
            }
            c.strokePath()
        case .text:
            let font=CTFontCreateWithName("Helvetica-Bold" as CFString,width*6,nil)
            let line=CTLineCreateWithAttributedString(NSAttributedString(string:label,attributes:[
                .font:font, .foregroundColor:NSColor.white]))
            let size=CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil))
            c.translateBy(x:end.x,y:end.y)
            c.fill(CGRect(x:0,y:0,width:size+width*3,height:width*9))
            c.translateBy(x:width*1.5,y:width*6.5)
            c.scaleBy(x:1,y:-1)
            c.textMatrix = .identity; c.textPosition = .zero
            CTLineDraw(line,c)
        }
    }
}

private func flatten(_ pages:[Shot], _ marks:[Stroke]) throws -> [Shot] {
    var top=0
    return try pages.map { shot in
        let im=shot.image
        let bounds=CGRect(x:0,y:top,width:im.width,height:im.height)
        defer { top += im.height }
        let local=marks.filter { $0.extent.intersects(bounds) }
        guard !local.isEmpty else { return shot }
        // Rebuild only touched strips. The exporter gets a fresh bitmap, never
        // the unredacted image with a removable PDF annotation on top of it.
        guard let c=canvas(im.width,im.height) else { throw SaveError.failed }
        c.draw(im,in:CGRect(origin:.zero,size:bounds.size))
        c.translateBy(x:0,y:bounds.maxY); c.scaleBy(x:1,y:-1)
        local.forEach { $0.draw(c) }
        guard let output=c.makeImage() else { throw SaveError.failed }
        return Shot(image:output,detail:shot.detail)
    }
}

private final class EditPaper:NSView {
    override var isFlipped:Bool { true }
    var pages=[Shot]()
    var marks=[Stroke]()
    var add:((Stroke)->Void)?
    var current:Stroke?
    var tool=Tool.cover
    var label=""
    var scale:CGFloat=1
    var imageRect=CGRect.zero

    override func resetCursorRects() { addCursorRect(imageRect,cursor:.crosshair) }
    func point(_ event:NSEvent)->CGPoint {
        let p=convert(event.locationInWindow,from:nil)
        return CGPoint(x:(min(max(p.x,imageRect.minX),imageRect.maxX)-imageRect.minX)/scale,
                       y:(min(max(p.y,imageRect.minY),imageRect.maxY)-imageRect.minY)/scale)
    }
    override func mouseDown(with event:NSEvent) {
        guard imageRect.contains(convert(event.locationInWindow,from:nil)),
              let first=pages.first else {return}
        let p=point(event)
        let weight=max(2,min(18,CGFloat(first.image.width)/340))
        current=Stroke(tool:tool,start:p,width:weight,label:label,end:p)
        needsDisplay=true
    }
    override func mouseDragged(with event:NSEvent) {
        guard current != nil else {return}
        autoscroll(with:event)
        current?.end=point(event); needsDisplay=true
    }
    override func mouseUp(with event:NSEvent) {
        guard var item=current else {return}
        current=nil; needsDisplay=true
        item.end=point(event)
        if item.isValid {add?(item)}
    }
    override func draw(_ dirtyRect:NSRect) {
        guard let c=NSGraphicsContext.current?.cgContext else {return}
        c.saveGState()
        defer {c.restoreGState()}
        c.clip(to:imageRect)
        c.translateBy(x:imageRect.minX,y:imageRect.minY)
        c.scaleBy(x:scale,y:scale)
        let visible=c.boundingBoxOfClipPath
        var y:CGFloat=0
        for shot in pages {
            let im=shot.image
            let slot=CGRect(x:0,y:y,width:CGFloat(im.width),height:CGFloat(im.height))
            if visible.intersects(slot) {
                c.saveGState()
                c.translateBy(x:0,y:slot.maxY); c.scaleBy(x:1,y:-1)
                c.draw(im,in:CGRect(origin:.zero,size:slot.size))
                c.restoreGState()
            }
            y=slot.maxY
            if y>visible.maxY {break}
        }
        for item in marks where item.extent.intersects(visible) {item.draw(c)}
        current?.draw(c)
    }
}

private final class EditScroll:NSScrollView {
    let paper=EditPaper()
    var zoom:CGFloat=1
    override func layout() {
        super.layout()
        guard let first=paper.pages.first, contentSize.width>48 else {return}
        let oldScale=paper.scale
        let center=paper.visibleRect
        let scale=(contentSize.width-32)*zoom/CGFloat(first.image.width)
        let size=CGSize(width:CGFloat(first.image.width)*scale,
                        height:CGFloat(paper.pages.reduce(0){$0+$1.image.height})*scale)
        let frame=CGSize(width:max(contentSize.width,size.width+32),
                         height:max(contentSize.height,size.height+32))
        guard paper.frame.size != frame || oldScale != scale else {return}
        let x=(center.midX-paper.imageRect.minX)/oldScale
        let y=(center.midY-paper.imageRect.minY)/oldScale
        paper.scale=scale
        paper.imageRect=CGRect(x:(frame.width-size.width)/2,y:(frame.height-size.height)/2,
                               width:size.width,height:size.height)
        paper.setFrameSize(frame)
        if !center.isEmpty {
            paper.scroll(CGPoint(x:paper.imageRect.minX+x*scale-contentSize.width/2,
                                 y:paper.imageRect.minY+y*scale-contentSize.height/2))
        } else {paper.scroll(.zero)}
        window?.invalidateCursorRects(for:paper)
        paper.needsDisplay=true
    }
}

private struct EditSurface:NSViewRepresentable {
    let pages:[Shot], tool:Tool, label:String, zoom:CGFloat, marks:[Stroke], add:(Stroke)->Void
    func makeNSView(context:Context)->EditScroll {
        let view=EditScroll()
        view.hasVerticalScroller=true; view.hasHorizontalScroller=true
        view.drawsBackground=false
        view.paper.pages=pages
        view.documentView=view.paper
        return view
    }
    func updateNSView(_ view:EditScroll,context:Context) {
        view.paper.add=add
        view.paper.tool=tool; view.paper.label=label
        view.paper.marks=marks; view.paper.needsDisplay=true
        if view.zoom != zoom {view.zoom=zoom; view.needsLayout=true}
    }
}

struct EditSheet:View {
    let pages:[Shot]
    let apply:([Shot])->Void
    @Environment(\.dismiss) private var dismiss
    @State private var marks=[Stroke]()
    @State private var redo=[Stroke]()
    @State private var selected=Tool.cover
    @State private var label=""
    @State private var zoom:CGFloat=1
    @State private var busy=false
    @State private var failed=false

    private func commit() {
        let list=pages, strokes=marks
        busy=true
        Task { @MainActor in
            do {
                let result=try await Task.detached(priority:.userInitiated) {
                    try flatten(list,strokes)
                }.value
                apply(result); dismiss()
            } catch {busy=false; failed=true}
        }
    }

    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Text("标注与遮挡").font(.headline)
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction).controlSize(.large)
                Button("应用"){commit()}.buttonStyle(Action()).disabled(marks.isEmpty)
                    .opacity(marks.isEmpty ? 0.5:1)
            }.padding(.horizontal,20).frame(height:56)
            Divider()
            HStack(spacing:5) {
                ForEach(Tool.allCases,id:\.self) { tool in
                    Button {selected=tool} label:{
                        Label(tool.rawValue,systemImage:tool.icon)
                            .padding(.horizontal,10).frame(height:30)
                            .foregroundStyle(selected==tool ? blue:ink)
                            .background(selected==tool ? blue.opacity(0.10):.clear,in:RoundedRectangle(cornerRadius:8))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Spacer()
                Button {if let last=marks.popLast(){redo.append(last)}} label:{Image(systemName:"arrow.uturn.backward")}
                    .help("撤销").disabled(marks.isEmpty)
                Button {if let last=redo.popLast(){marks.append(last)}} label:{Image(systemName:"arrow.uturn.forward")}
                    .help("重做").disabled(redo.isEmpty)
                Divider().frame(height:18).padding(.horizontal,6)
                Button {zoom-=0.25} label:{Image(systemName:"minus")}.disabled(zoom<=0.5)
                Button("\(Int(zoom*100))%"){zoom=1}.buttonStyle(.plain).monospacedDigit().frame(width:48).help("适应宽度")
                Button {zoom+=0.25} label:{Image(systemName:"plus")}.disabled(zoom>=3)
            }.padding(.horizontal,16).frame(height:48)
            Divider()
            EditSurface(pages:pages,tool:selected,label:label.trimmingCharacters(in:.whitespacesAndNewlines),zoom:zoom,marks:marks) {
                marks.append($0); redo.removeAll()
            }.frame(maxWidth:.infinity,maxHeight:.infinity).background(base)
            Divider()
            HStack(spacing:9) {
                if selected == .text {
                    TextField("输入标注文字",text:$label).frame(width:280)
                    Text("点击图片放置，按住拖动调整位置。")
                } else {
                    Image(systemName:"lock.fill").foregroundStyle(teal)
                    Text("在图上拖动标注。遮挡会覆盖原始像素，应用后无法撤销。")
                }
                Spacer()
                Text("\(marks.count) 处标注").monospacedDigit()
            }.font(.system(size:12)).foregroundStyle(muted).padding(.horizontal,20).frame(height:44)
        }
        .frame(width:810,height:552).background(.white).foregroundStyle(ink)
        .disabled(busy).interactiveDismissDisabled(busy || !marks.isEmpty)
        .overlay {if busy {ProgressView("正在应用…").padding(22).panel()}}
        .alert("标注失败",isPresented:$failed){Button("好"){}}
            message:{Text("内存不足，原有截图已保留。")}
    }
}
