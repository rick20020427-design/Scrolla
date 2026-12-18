import SwiftUI
import Combine

// Resize the actual window on hover so a collapsed tab never intercepts clicks
// meant for an app below it. The tracking area is local to this panel only.
private final class TabContent:NSHostingView<TabFace> {
    var hover:((Bool)->Void)?
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func mouseEntered(with event:NSEvent){super.mouseEntered(with:event);hover?(true)}
    override func mouseExited(with event:NSEvent){super.mouseExited(with:event);hover?(false)}
}

final class TopTab:NSPanel {
    override var canBecomeKey:Bool {false}
    override var canBecomeMain:Bool {false}
    private let available:()->Bool
    private let face:TabContent
    private var observers=Set<AnyCancellable>()

    init(session:Session,modes:[Mode],available:@escaping ()->Bool,choose:@escaping (Int)->Void){
        self.available=available
        face=TabContent(rootView:TabFace(modes:modes,choose:choose))
        super.init(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isReleasedWhenClosed=false
        isOpaque=false
        backgroundColor = .clear
        level = .floating
        hidesOnDeactivate=false
        collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        acceptsMouseMovedEvents=true
        face.sizingOptions=[]
        face.addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited],owner:face,userInfo:nil))
        face.hover={ [weak self] inside in
            // Recheck after expansion to ignore false exits during a frame change.
            DispatchQueue.main.asyncAfter(deadline:.now() + (inside ? 0.08:0.16)) { [weak self] in
                guard let self,self.isVisible,self.frame.contains(NSEvent.mouseLocation)==inside else{return}
                self.place(expanded:inside)
            }
        }
        contentView=face
        session.objectWillChange.receive(on:DispatchQueue.main).sink{ [weak self] _ in
            self?.refresh()
        }.store(in:&observers)
        for note in [NSWindow.didBecomeKeyNotification,NSWindow.didResignKeyNotification,
                     NSWindow.willBeginSheetNotification,NSWindow.didEndSheetNotification,
                     NSApplication.didChangeScreenParametersNotification] {
            NotificationCenter.default.publisher(for:note).receive(on:DispatchQueue.main)
                .sink{ [weak self] _ in self?.refresh() }.store(in:&observers)
        }
        refresh()
    }
    func invalidate(){
        observers.removeAll()
        face.hover=nil
        orderOut(nil)
    }
    private func refresh(){
        guard available() else{if isVisible{orderOut(nil)};return}
        place(expanded:isVisible && face.rootView.expanded)
        if !isVisible {orderFrontRegardless()}
    }
    private func place(expanded:Bool){
        guard let area=NSScreen.screens.first?.visibleFrame else{return}
        let width:CGFloat=expanded ? 344:54, height:CGFloat=expanded ? 84:18
        let anchor=min(area.minX+area.width*0.78,area.maxX-180)
        let box=CGRect(x:round(anchor-width/2),y:area.maxY-height,width:width,height:height)
        if face.rootView.expanded != expanded {face.rootView.expanded=expanded}
        if box != frame {setFrame(box,display:true)}
    }
}

private struct TabFace:View {
    let modes:[Mode]
    let choose:(Int)->Void
    var expanded=false
    @State private var highlighted:Int?
    var body:some View {
        VStack(spacing:4) {
            HStack(spacing:5){
                Image(nsImage:CaptureMark.menu).renderingMode(.template).resizable().frame(width:14,height:14).accessibilityLabel("Scrolla")
                if expanded {Text("Scrolla").fontWeight(.semibold)}
            }.font(.system(size:11)).frame(height:18)
            if expanded {
                HStack(spacing:5){
                    ForEach(modes.indices,id:\.self){index in
                        let mode=modes[index]
                        Button {choose(index)}label:{
                            VStack(spacing:4){
                                Image(systemName:mode.icon).font(.system(size:16,weight:.medium))
                                Text(mode.rawValue).font(.system(size:12,weight:.medium))
                            }.frame(maxWidth:.infinity,maxHeight:.infinity)
                                .background(highlighted==index ? blue:.white.opacity(0.1),in:RoundedRectangle(cornerRadius:9))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).onHover{highlighted=$0 ? index:nil}
                    }
                }.padding([.horizontal,.bottom],8)
            }
        }.foregroundStyle(.white).frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(expanded ? ink:blue,in:UnevenRoundedRectangle(bottomLeadingRadius:10,bottomTrailingRadius:10))
            .onChange(of:expanded){_,_ in highlighted=nil}
    }
}
