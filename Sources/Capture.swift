import SwiftUI
import ScreenCaptureKit

final class SelectPanel:NSPanel {
    override var canBecomeKey:Bool {true}
}
final class Marquee:NSView {
    var still:CGImage?
    var startPoint:NSPoint?
    var box:CGRect = .zero
    var complete:((CGRect?)->Void)?
    override var acceptsFirstResponder:Bool {true}
    override func resetCursorRects(){addCursorRect(bounds,cursor:.crosshair)}
    override func keyDown(with e:NSEvent){if e.keyCode==53{complete?(nil)}}
    override func rightMouseDown(with e:NSEvent){complete?(nil)}
    override func mouseDown(with e:NSEvent){ startPoint=e.locationInWindow }
    override func mouseDragged(with e:NSEvent){
        guard let p=startPoint else{return}
        let q=e.locationInWindow
        box=CGRect(x:min(p.x,q.x),y:min(p.y,q.y),width:abs(p.x-q.x),height:abs(p.y-q.y)).intersection(bounds).integral
        needsDisplay=true
    }
    override func mouseUp(with e:NSEvent){mouseDragged(with:e);complete?(box.width>=120 && box.height>=90 ? box:nil)}
    override func draw(_ dirtyRect:NSRect) {
        if let still {
            NSGraphicsContext.current?.cgContext.draw(still,in:bounds)
            let mask=NSBezierPath(rect:bounds)
            if box.width>0{mask.appendRect(box)}
            mask.windingRule = .evenOdd
            NSColor.black.withAlphaComponent(box.width>0 ? 0.45:0.08).setFill();mask.fill()
        }else{ NSColor.black.withAlphaComponent(0.43).setFill();bounds.fill() }
        if box.width>0 {
            if still==nil{box.fill(using:.clear)}
            NSColor.systemTeal.setStroke()
            let p=NSBezierPath(rect:box.insetBy(dx:-1,dy:-1));p.lineWidth=2;p.stroke()
        }
        let s=box.width>0 ? "  \(Int(box.width)) × \(Int(box.height)) pt  " : "   拖动框选正文区域    ·    避开工具栏和滚动条    ·    Esc 取消   "
        let attrs:[NSAttributedString.Key:Any]=[.foregroundColor:NSColor.white,.font:NSFont.systemFont(ofSize:15,weight:.medium)]
        let size=s.size(withAttributes:attrs)
        let x=box.width>0 ? min(box.minX,bounds.width-size.width-12) : (bounds.width-size.width)/2
        let y=box.width>0 ? max(12,box.minY-36) : still==nil ? bounds.height/2 : 14
        NSColor.black.withAlphaComponent(0.84).setFill()
        NSBezierPath(roundedRect:CGRect(x:x-5,y:y-7,width:size.width+10,height:size.height+14),xRadius:9,yRadius:9).fill()
        s.draw(at:NSPoint(x:x,y:y),withAttributes:attrs)
    }
}
final class Session:ObservableObject {
    @Published var editing=false
    @Published var textResult:String?
    @Published var activity="正在导出…"
    @Published var notice=""
    private var feed:ScrollFrames?
    @Published var mode=Mode.roll
    @Published var pages=[Shot]()
    @Published var reviewing=false;@Published var paused=false {didSet {feed?.pause(paused);if !paused && oldValue && mode == .roll {force=true}}};@Published var warning=false;@Published var busy=false
    @Published var info="";@Published var count=0;@Published var height=0;@Published var dup=0;@Published var index=0
    @Published var delay=0.32
    @Published var zoom:CGFloat=1
    @Published var error:String?
    @Published var mini:CGImage?
    var win:NSWindow!
    var panels=[NSPanel]()
    var hud:NSPanel?
    var run:Task<Void,Never>?
    var gen=0,force=false
    var pickerMonitor:Any?
    @Published var windingDown=false
    @Published var removed=[(Int,Shot)]()
    func stopAfterFrame(){
        if paused { finish();return }
        windingDown=true
        info="正在收尾…"
    }
    func present(){
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func dismissPicker(){
        if let m=pickerMonitor {NSEvent.removeMonitor(m);pickerMonitor=nil}
        panels.forEach{$0.orderOut(nil);$0.contentView=nil};panels=[]
    }
    @Published var locked=true
    @Published var windows=[SCWindow]()
    @Published var selecting=false
    func pickWindow(){
        busy=true
        Task { @MainActor in
            defer {busy=false}
            do{
                let data=try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
                windows=data.windows.filter{ $0.windowLayer==0 && $0.owningApplication?.processID != ProcessInfo.processInfo.processIdentifier && $0.frame.width>180 && $0.frame.height>120 && !($0.title ?? "").isEmpty }
                selecting=true
            }catch{self.error=error.localizedDescription}
        }
    }
    func pickRegion(_ target:SCWindow){
        selecting=false;busy=true
        Task { @MainActor in
            defer {busy=false;windows=[]}
            do{
                let filter=SCContentFilter(desktopIndependentWindow:target)
                let cfg=SCStreamConfiguration()
                let scale=CGFloat(filter.pointPixelScale)
                cfg.width=Int(target.frame.width*scale);cfg.height=Int(target.frame.height*scale)
                cfg.showsCursor=false;cfg.ignoreShadowsSingleWindow=true
                let still=try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:cfg)
                guard let screen=win.screen ?? NSScreen.main else{return}
                let sf=screen.visibleFrame
                let k=min(1040/CGFloat(still.width),min((sf.width-80)/CGFloat(still.width),(sf.height-80)/CGFloat(still.height)))
                let size=NSSize(width:floor(CGFloat(still.width)*k),height:floor(CGFloat(still.height)*k))
                let area=NSRect(origin:.zero,size:size)
                let panel=SelectPanel(contentRect:area,styleMask:.borderless,backing:.buffered,defer:false)
                panel.hasShadow=true;panel.hidesOnDeactivate=false;panel.level = .floating
                let v=Marquee(frame:area);v.still=still
                v.complete = {[weak self] box in
                    guard let self else{return}
                    self.dismissPicker()
                    if let box {
                        let x=CGFloat(still.width)/size.width,y=CGFloat(still.height)/size.height
                        let crop=CGRect(x:box.minX*x,y:(size.height-box.maxY)*y,width:box.width*x,height:box.height*y).integral
                        if self.mode == .single {
                            guard let page=stripRegion(still,crop) else {self.present();self.error="无法截取所选区域";return}
                            self.showSingle(page);return
                        }
                        NSRunningApplication(processIdentifier:target.owningApplication?.processID ?? -1)?.activate()
                        self.start(screen,box,target,crop,cfg)
                    }else{self.present()}
                }
                win.orderOut(nil)
                panel.contentView=v;panels=[panel];panel.center();panel.makeKeyAndOrderFront(nil);panel.makeFirstResponder(v)
            }catch{self.error=error.localizedDescription}
        }
    }
    func showSingle(_ page:CGImage){
        removed=[];warning=false;dup=0;count=1;height=page.height
        committed=[Shot(image:page)];finish()
    }
    func choose(_ m:Mode){
        guard !busy,hud==nil,panels.isEmpty,!selecting,!reviewing else{return}
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            let a=NSAlert();a.messageText="需要屏幕录制权限"
            a.informativeText="在「隐私与安全性 → 屏幕与系统录音」中允许 Scrolla，再退出并重新打开。只采集你框选的可见区域。"
            a.addButton(withTitle:"打开系统设置");a.addButton(withTitle:"取消")
            if a.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            }
            return
        }
        mode=m;if locked {pickWindow();return};win.orderOut(nil)
        pickerMonitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown){[weak self] e in
            if e.keyCode==53{self?.dismissPicker();self?.present();return nil};return e
        }
        for screen in NSScreen.screens {
            let panel=SelectPanel(contentRect:screen.frame,styleMask:.borderless,backing:.buffered,defer:false)
            panel.setFrame(screen.frame,display:true)
            panel.isOpaque=false;panel.backgroundColor = .clear
            panel.level = .screenSaver;panel.hidesOnDeactivate=false
            panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
            let v=Marquee(frame:NSRect(origin:.zero,size:screen.frame.size))
            v.complete = {[weak self] box in
                guard let self else{return}
                self.dismissPicker()
                if let box {self.start(screen,box)}else{self.present()}
            }
            panel.contentView=v;panels.append(panel);panel.makeKeyAndOrderFront(nil);panel.makeFirstResponder(v)
        }
    }
    func start(_ screen:NSScreen,_ box:CGRect,_ target:SCWindow?=nil,_ crop:CGRect?=nil,_ wc:SCStreamConfiguration?=nil){
        guard let id=screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 else{present();error="无法识别显示器";return}
        let processor=Engine(mode);processor.delay=delay;windingDown=false;removed=[];committed=[]
        paused=false;warning=false;count=0;height=0;dup=0;force=false;mini=nil;info="正在连接屏幕…"
        let size=CGSize(width:560,height:68)
        let bar=NSPanel(contentRect:NSRect(origin:.zero,size:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        bar.backgroundColor = .clear;bar.isOpaque=false;bar.isMovableByWindowBackground=true;bar.hidesOnDeactivate=false
        bar.level = .floating;bar.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary];bar.hasShadow=true
        bar.contentView=NSHostingView(rootView:HUD(s:self))
        let sf=screen.frame, vf=screen.visibleFrame
        let py=sf.minY+box.minY>vf.minY+90 ? sf.minY+box.minY-84 : vf.maxY-80
        bar.setFrameOrigin(NSPoint(x:vf.midX-size.width/2,y:py));hud=bar
        NSApp.deactivate()
        if mode != .single {bar.orderFrontRegardless()}
        let roi=CGRect(x:box.minX,y:sf.height-box.maxY,width:box.width,height:box.height)
        let scale=screen.backingScaleFactor
        gen+=1;let key=gen
        run=Task { @MainActor in
            var pipe:ScrollFrames?
            defer {pipe?.stop();if self.feed === pipe {self.feed=nil}}
            do {
                let sources=try await SCShareableContent.excludingDesktopWindows(false,onScreenWindowsOnly:false)
                guard let display=sources.displays.first(where:{$0.displayID==id}),
                      let me=sources.applications.first(where:{$0.processID==ProcessInfo.processInfo.processIdentifier}) else{
                    if self.gen==key {self.finish();self.error="无法识别当前显示器或应用，请重新框选。"};return
                }
                let filter=target.map{SCContentFilter(desktopIndependentWindow:$0)} ?? SCContentFilter(display:display,excludingApplications:[me],exceptingWindows:[])
                let cfg=SCStreamConfiguration()
                cfg.sourceRect=roi;cfg.width=Int(box.width*scale);cfg.height=Int(box.height*scale)
                cfg.showsCursor=false;cfg.scalesToFit=true;cfg.captureResolution = .best;cfg.pixelFormat=kCVPixelFormatType_32BGRA
                if mode == .roll {
                    let live=ScrollFrames(crop:crop)
                    do {
                        try await live.begin(filter,wc ?? cfg)
                        pipe=live
                        guard gen==key else{return}
                        self.feed=live;live.pause(paused)
                    }catch {
                        // Some windows do not support a stream. Use one-shot frames.
                        live.stop()
                    }
                }
                let start=ProcessInfo.processInfo.systemUptime
                var lastPoll=start
                while gen==key && !Task.isCancelled {
                    if !paused || force {
                        let image:CGImage
                        let now=ProcessInfo.processInfo.systemUptime
                        if !windingDown && !force,let next=try pipe?.next() {
                            image=next;lastPoll=now
                        }else{
                            // A static screen may stop producing frames. Take a final
                            // snapshot on resume/finish, and recover a silent stream.
                            if pipe != nil && !windingDown && !force && now-lastPoll < (count==0 ? 0.6:1.5) {
                                try await Task.sleep(nanoseconds:12_000_000);continue
                            }
                            let frame=try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:wc ?? cfg)
                            lastPoll=now
                            if let crop {
                                guard let part=stripRegion(frame,crop) else{throw SaveError.failed}
                                image=part
                            }else{image=frame}
                        }
                        guard self.gen==key else{return}
                        let once=force;let ending=windingDown;force=false
                        if !paused || once {
                            await Task.detached(priority:.userInitiated){
                                processor.receive(image,time:ProcessInfo.processInfo.systemUptime,manual:once)
                                if ending && processor.mode == .deck && !processor.evaluated {
                                    processor.receive(image,time:ProcessInfo.processInfo.systemUptime+processor.delay+0.01)
                                }
                            }.value
                            guard self.gen==key else{return}
                            info=processor.status;warning=processor.warning;dup=processor.duplicates
                            if count != processor.shots.count {
                                committed=processor.shots;count=processor.shots.count;height=processor.shots.reduce(0){$0+$1.image.height};mini=image
                            }
                            if ending || mode == .single {finish();return}
                            if processor.full{finish();error="已达到本次内存或片段上限，请先导出再分段采集。";return}
                        }
                    }
                    if paused || mode == .deck {try await Task.sleep(nanoseconds:75_000_000)}
                }
            }catch{
                if gen==key {finish();self.error="屏幕采集已停止。"+error.localizedDescription}
            }
        }
    }
    func finish(){
        feed?.pause(true);notice="";gen+=1;run?.cancel();run=nil;hud?.orderOut(nil);hud?.contentView=nil;hud=nil;mini=nil
        // Snapshot only committed frames, published to the main thread after processing.
        pages=committed;committed=[];index=0;zoom=1;reviewing = !pages.isEmpty
        windingDown=false;present()
    }
    var committed=[Shot]()
    func home(){
        if !pages.isEmpty {
            let a=NSAlert();a.messageText="结束当前会话？";a.informativeText="未导出的截图将从内存清除。";a.addButton(withTitle:"继续查看");a.addButton(withTitle:"清除并返回")
            guard a.runModal() == .alertSecondButtonReturn else{return}
        }
        pages=[];removed=[];reviewing=false;dup=0;warning=false;index=0
    }
    func save(_ png:Bool){
        let p=NSSavePanel()
        p.allowedContentTypes=png ? [.png]:[.pdf]
        p.nameFieldStringValue="Scrolla-"+Date().formatted(.iso8601.year().month().day().dateSeparator(.dash))+(png ? ".png":".pdf")
        guard p.runModal() == .OK,let url=p.url else{return}
        let list=pages,m=mode;activity="正在导出…";busy=true
        Task { @MainActor in
            defer {busy=false}
            do{try await Task.detached{try writeDocument(list,mode:m,url:url,png:png)}.value
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {self.error=error.localizedDescription}
        }
    }
}

func stripRegion(_ frame:CGImage,_ crop:CGRect)->CGImage? {
    guard let part=frame.cropping(to:crop) else{return nil}
    return strip(part,0,part.height)
}
