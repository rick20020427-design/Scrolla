import AppKit
import Carbon.HIToolbox

/// Only register the three named combinations. No event tap or keyboard monitoring.
@MainActor final class QuickMenu:NSObject, NSMenuDelegate {
    private let s:Session
    private let item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    private let modes:[Mode]=[.roll,.deck,.single]
    private let preference="disableCaptureHotKeys"
    private let tabPreference="showTopCaptureTab"
    private var tab:TopTab?
    private var enabled:Bool { !UserDefaults.standard.bool(forKey:preference) }
    private var handler:EventHandlerRef?
    private var keys=[Int:EventHotKeyRef]()
    nonisolated private static let signature:UInt32=0x53434C41 // SCLA

    init(session:Session){
        s=session
        super.init()
        item.button?.image=CaptureMark.menu
        item.button?.setAccessibilityLabel("Scrolla")
        item.button?.toolTip="Scrolla · 快速采集"
        let menu=NSMenu(title:"Scrolla")
        menu.autoenablesItems=false
        menu.delegate=self
        item.menu=menu
        register()
        syncTab()
    }

    private func syncTab(){
        tab?.invalidate()
        tab=nil
        guard UserDefaults.standard.bool(forKey:tabPreference) else{return}
        tab=TopTab(session:s,modes:modes,available:{ [weak self] in self?.available == true }){ [weak self] index in
            DispatchQueue.main.async {self?.start(index)}
        }
    }
    @objc private func toggleTab(){
        UserDefaults.standard.set(tab == nil,forKey:tabPreference)
        syncTab()
    }

    private func register(){
        guard enabled else{return}
        let target=GetApplicationEventTarget()
        var spec=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        let installed=InstallEventHandler(target,{ _, event, pointer in
            guard let event,let pointer else{return OSStatus(eventNotHandledErr)}
            var id=EventHotKeyID()
            let result=GetEventParameter(event,EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id)
            guard result==noErr,id.signature==QuickMenu.signature else{return OSStatus(eventNotHandledErr)}
            let menu=Unmanaged<QuickMenu>.fromOpaque(pointer).takeUnretainedValue()
            let index=Int(id.id)
            DispatchQueue.main.async {
                if menu.keys[index] != nil {menu.start(index)}
            }
            return noErr
        },1,&spec,Unmanaged.passUnretained(self).toOpaque(),&handler)
        guard installed==noErr else{return}
        for (index,code) in [kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3].enumerated(){
            var ref:EventHotKeyRef?
            let id=EventHotKeyID(signature:Self.signature,id:UInt32(index))
            if RegisterEventHotKey(UInt32(code),UInt32(controlKey | shiftKey),id,target,0,&ref)==noErr{
                keys[index]=ref
            }
        }
    }
    func stop(){
        for ref in keys.values {UnregisterEventHotKey(ref)}
        keys.removeAll()
        if let handler {RemoveEventHandler(handler);self.handler=nil}
    }
    @objc private func toggleKeys(){
        UserDefaults.standard.set(enabled,forKey:preference)
        stop()
        register()
    }

    private var available:Bool {
        s.hud == nil && s.panels.isEmpty && !s.busy && !s.selecting &&
            s.win.attachedSheet == nil && NSApp.modalWindow == nil
    }
    @objc func showWindow(){
        if let hud=s.hud {hud.orderFrontRegardless();return}
        if let panel=s.panels.last {panel.makeKeyAndOrderFront(nil);return}
        if s.win.isMiniaturized {s.win.deminiaturize(nil)}
        s.present()
    }
    @objc private func choose(_ sender:NSMenuItem){
        let index=sender.tag
        DispatchQueue.main.async {self.start(index)}
    }
    private func start(_ index:Int){
        guard available,modes.indices.contains(index) else{return}
        showWindow()
        if s.reviewing {s.home()}
        guard available,!s.reviewing else{return}
        s.choose(modes[index])
    }
    @objc private func pause(){
        if s.hud != nil && !s.windingDown {s.paused.toggle()}
    }
    @objc private func finish(){
        if s.hud != nil && !s.windingDown {s.stopAfterFrame()}
    }
    @objc private func quit(){NSApp.terminate(nil)}

    func menuNeedsUpdate(_ menu:NSMenu){
        menu.removeAllItems()
        @discardableResult func add(_ title:String,_ action:Selector,_ icon:String?=nil,_ active:Bool=true)->NSMenuItem{
            let row=menu.addItem(withTitle:title,action:action,keyEquivalent:"")
            row.target=self
            row.isEnabled=active
            if let icon {row.image=NSImage(systemSymbolName:icon,accessibilityDescription:nil)}
            return row
        }
        if s.hud != nil {
            add("显示采集浮条",#selector(showWindow),"rectangle.topthird.inset.filled")
            add(s.paused ? "继续采集":"暂停采集",#selector(pause),s.paused ? "play":"pause",!s.windingDown)
            add("完成采集",#selector(finish),"checkmark.circle",!s.windingDown)
        }else{
            add(s.reviewing ? "返回截图预览":"打开 Scrolla",#selector(showWindow),"macwindow")
            menu.addItem(.separator())
            for (index,mode) in modes.enumerated(){
                let row=add(mode.rawValue,#selector(choose(_:)),mode.icon,available)
                row.tag=index
                if keys[index] != nil {
                    row.keyEquivalent=String(index+1)
                    row.keyEquivalentModifierMask=[.control,.shift]
                }else if enabled{
                    row.title += "  ·  ⌃⇧\(index+1) 不可用"
                    row.toolTip="快捷键可能已被占用，仍可点按菜单采集。"
                }
            }
        }
        menu.addItem(.separator())
        add("顶部快捷浮条",#selector(toggleTab)).state=tab == nil ? .off:.on
        add("启用全局快捷键",#selector(toggleKeys)).state=enabled ? .on:.off
        add("退出 Scrolla",#selector(quit),nil,!s.busy && NSApp.modalWindow == nil && s.win.attachedSheet == nil)
    }
}
