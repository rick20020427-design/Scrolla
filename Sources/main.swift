import SwiftUI
import ScreenCaptureKit
class Delegate:NSObject, NSApplicationDelegate, NSWindowDelegate {
    let s=Session()
    private var quick:QuickMenu?
    func applicationDidFinishLaunching(_ notification:Notification){
        let menu=NSMenu()
        let item=menu.addItem(withTitle:"Scrolla",action:nil,keyEquivalent:"")
        let sub=NSMenu();item.submenu=sub
        sub.addItem(withTitle:"关于 Scrolla",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        sub.addItem(.separator())
        sub.addItem(withTitle:"退出 Scrolla",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit=NSMenu()
        menu.addItem(withTitle:"编辑",action:nil,keyEquivalent:"").submenu=edit
        for (title,sel,k) in [("撤销","undo:","z"),("剪切","cut:","x"),("拷贝","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")]{
            edit.addItem(withTitle:title,action:Selector(sel),keyEquivalent:k)
        }
        let windows=NSMenu(title:"窗口")
        menu.addItem(withTitle:"窗口",action:nil,keyEquivalent:"").submenu=windows
        windows.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        windows.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        NSApp.mainMenu=menu
        let w=NSWindow(contentRect:NSRect(x:0,y:0,width:958,height:666),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        w.title="Scrolla";w.titleVisibility = .hidden;w.titlebarAppearsTransparent=true
        w.isReleasedWhenClosed=false;w.appearance=NSAppearance(named:.aqua)
        w.backgroundColor=NSColor(base);w.delegate=self
        s.win=w;w.contentView=NSHostingView(rootView:Root(s:s))
        w.setContentSize(NSSize(width:958,height:666));w.center()
        if CommandLine.arguments.contains("--snapshot"){
            let v=w.contentView!;v.layoutSubtreeIfNeeded()
            let bitmap=v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:bitmap)
            try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments.last!))
            exit(0)
        }
        UserDefaults.standard.register(defaults:["showTopCaptureTab":true])
        quick=QuickMenu(session:s)
        s.present()
    }
    func windowShouldClose(_ sender:NSWindow)->Bool{
        // Keep the current review in memory while Scrolla stays in the menu bar.
        !s.busy && sender.attachedSheet == nil
    }
    func applicationWillTerminate(_ notification:Notification){quick?.stop()}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{false}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{
        if s.busy || s.win.attachedSheet != nil || NSApp.modalWindow != nil{return .terminateCancel}
        if s.hud != nil {s.finish();return .terminateCancel}
        if s.reviewing {quick?.showWindow();s.home();if s.reviewing{return .terminateCancel}}
        return .terminateNow
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{
        quick?.showWindow()
        return false
    }
}
let app=NSApplication.shared
let delegate=Delegate()
app.setActivationPolicy(.regular);app.delegate=delegate;app.run()
