import SwiftUI
let ink=Color(red:0.102,green:0.125,blue:0.19)
let muted=Color(red:0.36,green:0.406,blue:0.48)
let blue=Color(red:0.24,green:0.32,blue:0.90)
let teal=Color(red:0.02,green:0.48,blue:0.45)
let base=Color(red:0.956,green:0.964,blue:0.98)
extension View{
    func panel(_ color:Color = .white,_ r:CGFloat=16)->some View{
        background(RoundedRectangle(cornerRadius:r,style:.continuous).fill(color))
        .overlay(RoundedRectangle(cornerRadius:r,style:.continuous).stroke(ink.opacity(0.07)))
    }
}
struct Action:ButtonStyle {
    var bg:Color = blue
    func makeBody(configuration c:Configuration)->some View{
        c.label.font(.system(size:13,weight:.semibold)).padding(.horizontal,16).frame(height:36)
            .foregroundStyle(.white).background(bg,in:RoundedRectangle(cornerRadius:10))
            .opacity(c.isPressed ? 0.7:1)
    }
}
struct Symbol:View {
    var body:some View {
        ZStack{
            RoundedRectangle(cornerRadius:10,style:.continuous).fill(LinearGradient(colors:[Color(red:0.12,green:0.76,blue:0.97),Color(red:0.09,green:0.42,blue:0.96),Color(red:0.22,green:0.21,blue:0.86)],startPoint:.topLeading,endPoint:.bottomTrailing))
            Image(nsImage:CaptureMark.menu).renderingMode(.template).resizable().frame(width:28,height:28).foregroundStyle(.white).accessibilityHidden(true)
        }.frame(width:36,height:36)
    }
}
struct Art:View {
    let roll:Bool
    var hue:Color {roll ? blue:teal}
    var body:some View {
        ZStack{
            LinearGradient(colors:[hue.opacity(0.14),hue.opacity(0.055)],startPoint:.topLeading,endPoint:.bottomTrailing)
            Canvas {ctx,size in
                for i in stride(from:4,to:Int(size.width),by:15){
                    for j in stride(from:6,to:Int(size.height),by:15){
                        ctx.fill(Path(ellipseIn:CGRect(x:CGFloat(i),y:CGFloat(j),width:1.4,height:1.4)),with:.color(hue.opacity(0.16)))
                    }
                }
            }
            if roll {
                VStack(alignment:.leading,spacing:9) {
                    HStack {Text("Q4").font(.system(size:23,weight:.heavy)); Spacer();Image(systemName:"chart.xyaxis.line")}.foregroundStyle(hue)
                    HStack(alignment:.bottom,spacing:5){
                        ForEach(0..<10){i in RoundedRectangle(cornerRadius:2).fill(hue.opacity(i==9 ? 1:0.48)).frame(width:9,height:CGFloat([12,20,16,32,24,38,29,39,37,48][i]))}
                    }
                    ForEach(0..<6){i in HStack {Capsule().fill(ink.opacity(0.14)).frame(width:i%2==0 ? 59:75,height:4);Spacer();Capsule().fill(hue.opacity(0.3)).frame(width:34,height:4)}}
                }.frame(width:135).padding(15).background(.white,in:RoundedRectangle(cornerRadius:9)).shadow(color:blue.opacity(0.17),radius:12,y:8).offset(y:23)
                Rectangle().fill(hue.opacity(0.05)).frame(width:197,height:112).overlay(RoundedRectangle(cornerRadius:6).stroke(hue,lineWidth:1.5))
                Image(systemName:"arrow.down").font(.system(size:16,weight:.bold)).padding(10).background(hue,in:Circle()).foregroundStyle(.white).offset(x:98,y:22)
            }else{
                ForEach(0..<3){i in
                    HStack(spacing:18){
                        VStack(alignment:.leading,spacing:7){
                            Text("0\(i+1)").font(.system(size:25,weight:.bold,design:.rounded))
                            ForEach(0..<3){k in Capsule().fill(hue.opacity(0.25)).frame(width:k==2 ? 34:54,height:4)}
                        }
                        Circle().trim(from:0.02,to:0.71).stroke(hue, lineWidth:13).frame(width:52,height:52)
                            .background(Circle().stroke(hue.opacity(0.18),lineWidth:13))
                    }.foregroundStyle(hue).frame(width:171,height:102)
                    .background(i==2 ? Color.white:Color(red:0.69,green:0.89,blue:0.85),in:RoundedRectangle(cornerRadius:10))
                    .shadow(color:teal.opacity(0.23),radius:9,y:6).rotationEffect(.degrees(Double(i-2)*5))
                    .offset(x:CGFloat(i-1)*27,y:CGFloat(i-1)*12)
                }
                Image(systemName:"checkmark").font(.system(size:15,weight:.bold)).padding(10).background(hue,in:Circle()).foregroundStyle(.white).offset(x:108,y:50)
            }
        }.frame(height:175).clipShape(RoundedRectangle(cornerRadius:13))
    }
}
struct Choice:View {
    @ObservedObject var s:Session
    let m:Mode
    @State var hovered=false
    var roll:Bool {m == .roll}
    var body:some View {
        Button{ s.choose(m) }label:{
            VStack(alignment:.leading,spacing:0){
                Art(roll:roll)
                VStack(alignment:.leading,spacing:10){
                    HStack{
                        Text(m.rawValue).font(.system(size:21,weight:.bold))
                        Spacer()
                        Image(systemName:"arrow.up.right").font(.system(size:16,weight:.semibold)).foregroundStyle(roll ? blue:teal)
                    }
                    Text(roll ? "框选 PDF 或表格，向下滚动。\n可停顿和回滑，自动接续新内容。" : "框选演示区域，照常翻页。\n自动保留稳定画面，跳过重复页。")
                        .font(.system(size:13)).lineSpacing(4).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Text("框选区域").fontWeight(.semibold);Spacer()
                        Text(roll ? "⌘ 1":"⌘ 2").font(.system(size:12,weight:.medium))
                    }.foregroundStyle(roll ? blue:teal).padding(.top,9)
                }.padding(14).padding(.top,4)
            }.padding(10).panel(.white,21)
            .overlay(RoundedRectangle(cornerRadius:21).stroke((roll ? blue:teal).opacity(hovered ? 0.6:0)))
            .shadow(color:ink.opacity(hovered ? 0.11:0.04),radius:13,y:6)
        }.buttonStyle(.plain).onHover{hovered=$0}.offset(y:hovered ? -3:0).animation(.easeOut(duration:0.16),value:hovered)
        .keyboardShortcut(roll ? "1":"2",modifiers:.command)
    }
}
struct Home:View {
    @ObservedObject var s:Session
    var body:some View {
        VStack(alignment:.leading,spacing:0){
            HStack{
                Symbol();Text("Scrolla").font(.system(size:21,weight:.bold))
                Spacer()
                Button { if let u=Bundle.main.url(forResource:"Practice",withExtension:"html"){NSWorkspace.shared.open(u)} } label: {
                    Label("打开练习文档",systemImage:"doc.text").font(.system(size:12,weight:.medium)).foregroundStyle(blue).padding(9)
                }.buttonStyle(.plain).help("使用默认浏览器打开本地虚构示例")
                Label("仅本机处理",systemImage:"lock.fill").font(.system(size:12,weight:.medium)).foregroundStyle(teal)
                    .padding(.horizontal,12).padding(.vertical,7).panel(teal.opacity(0.075),20)
            }
            Spacer()
            HStack {
                Text("开始采集").font(.system(size:31,weight:.bold))
                Spacer()
                Button {s.choose(.single)} label:{Label("区域截图   ⌘ 3",systemImage:"viewfinder")}
                    .buttonStyle(Action()).keyboardShortcut("3",modifiers:.command)
            }.padding(.bottom,8)
            Text(s.locked ? "选择采集方式，再从指定窗口中框选正文。":"按屏幕位置采集，覆盖选区的其他窗口也会入镜。").foregroundStyle(muted)
            HStack(spacing:20){Choice(s:s,m:.roll);Choice(s:s,m:.deck)}.padding(.vertical,18)
            HStack{
                Label("翻页稳定等待",systemImage:"timer")
                Picker("",selection:$s.delay){
                    Text("快速  0.16 s").tag(0.16);Text("标准  0.32 s").tag(0.32);Text("动画  0.8 s").tag(0.8)
                }.labelsHidden().frame(width:131)
                Spacer()
                Toggle("锁定指定窗口",isOn:$s.locked).toggleStyle(.switch).controlSize(.small).font(.system(size:12))
            }.foregroundStyle(muted)
            HStack(spacing:6) {
                Image(systemName:"menubar.rectangle")
                Text("关闭窗口后可从菜单栏打开").fontWeight(.medium)
                Spacer()
                Text("全局快捷键   ⌃ ⇧ 1   长截图      ⌃ ⇧ 2   幻灯片      ⌃ ⇧ 3   区域")
            }.font(.system(size:11)).foregroundStyle(muted).padding(.top,16)
            Spacer()
        }.padding(.horizontal,46).padding(.top,14).padding(.bottom,12).frame(maxWidth:1080).disabled(s.busy)
        .sheet(isPresented:$s.selecting){
            VStack(alignment:.leading,spacing:12){
                HStack{Text("选择采集窗口").font(.title2.bold());Spacer();Button("取消"){s.selecting=false;s.windows=[]}.keyboardShortcut(.cancelAction)}
                Text("在窗口预览中拖动框选正文。请保持目标窗口大小和内容布局不变。").foregroundStyle(muted)
                List(s.windows,id:\.windowID){w in
                    Button{ s.pickRegion(w) }label:{
                        HStack{Image(systemName:"macwindow").foregroundStyle(blue);Text(w.owningApplication?.applicationName ?? "").bold();Text(w.title ?? "").lineLimit(1);Spacer();Image(systemName:"chevron.right")}.contentShape(Rectangle()).padding(.vertical,5)
                    }.buttonStyle(.plain)
                }
            }.padding(24).frame(width:655,height:460)
        }
    }
}
struct HUD:View{
    @State private var compare=false
    @ObservedObject var s:Session
    var body:some View{
        HStack(spacing:12){
            if let m=s.mini {
                Button {compare.toggle()} label:{
                    Image(decorative:m,scale:1).resizable().scaledToFit().frame(width:57,height:44).clipShape(RoundedRectangle(cornerRadius:4))
                }.buttonStyle(.plain).help("查看最后已保存的画面")
                .popover(isPresented:$compare){
                    VStack(alignment:.leading) {
                        Text("最后已保存的画面").bold()
                        Image(decorative:m,scale:1).resizable().scaledToFit().frame(width:400,height:285)
                    }.padding()
                }
            }
            else{Symbol()}
            VStack(alignment:.leading,spacing:4){
                HStack{Circle().fill(s.paused ? Color.yellow:s.warning ? Color.orange:Color.mint).frame(width:7,height:7)
                    Text(s.mode == .roll ? "\(s.height) px":"\(s.count) 页").font(.headline.monospacedDigit())
                }
                Text(s.paused ? "暂停采集" : s.info).font(.system(size:11)).foregroundStyle(s.warning ? Color.orange:.white.opacity(0.8)).lineLimit(1)
            }
            Spacer()
            if s.mode == .deck {Button("补拍"){s.force=true}.help("强制保留当前页")}
            Button(s.paused ? "继续":"暂停"){s.paused.toggle()}
            Button(s.windingDown ? "结束":"完成"){if s.windingDown {s.finish()} else {s.stopAfterFrame()}}.buttonStyle(Action())
        }.foregroundStyle(.white).padding(.horizontal,16).frame(width:560,height:68).background(ink,in:RoundedRectangle(cornerRadius:17)).environment(\.colorScheme,.dark)
    }
}
struct Review:View{
    @ObservedObject var s:Session
    var deck:Bool {s.mode == .deck}
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:14){
                Button{ s.home() }label:{Image(systemName:"chevron.left");Text("新建")}.buttonStyle(.plain)
                Divider().frame(height:20)
                Text(s.mode.rawValue).font(.headline)
                Spacer()
                Button{ s.editing=true } label:{Label("标注",systemImage:"pencil.tip.crop.circle")}.help("遮挡敏感信息、箭头、高亮、文字和方框")
                Button{ s.recognize() }label:{Label("提取文字",systemImage:"text.viewfinder")}.help(deck ? "识别当前幻灯片":"识别截图文字")
                Button{ s.copyCapture() }label:{Label(deck ? "复制本页":"复制图片",systemImage:"doc.on.doc")}.keyboardShortcut("c",modifiers:.command)
                Button(s.mode == .single ? "保存 PNG":"保存长图"){s.save(true)}.keyboardShortcut("s",modifiers:.command)
                Button{ s.save(false) }label:{Label("导出 PDF",systemImage:"arrow.up.doc")}.buttonStyle(Action())
            }.padding(.horizontal,24).frame(height:63).background(.white)
            Divider()
            HStack(spacing:0){
                if deck{
                    ScrollView {
                        LazyVStack(spacing:12) {
                            ForEach(Array(s.pages.enumerated()),id:\.element.id){i,shot in
                                Button{s.index=i}label:{
                                    VStack{
                                        Image(decorative:shot.image,scale:1).resizable().scaledToFit().frame(width:132).frame(maxHeight:127)
                                        HStack{Text(String(format:"%02d",i+1)).bold();Spacer();Text(shot.detail).foregroundStyle(teal)}.font(.caption)
                                    }.padding(8).panel(.white,9).overlay(RoundedRectangle(cornerRadius:9).stroke(i==s.index ? blue:.clear,lineWidth:2))
                                }.buttonStyle(.plain)
                            }
                        }.padding(14)
                    }.frame(width:178).background(.white.opacity(0.55))
                    Divider()
                }
                GeometryReader{geo in
                    ScrollView([.horizontal,.vertical]){
                        let width=(geo.size.width-64)*s.zoom
                        VStack(spacing:0) {
                            if deck, s.pages.indices.contains(s.index){
                                let item=s.pages[s.index]
                                Image(decorative:item.image,scale:1).resizable()
                                    .frame(width:width,height:width*CGFloat(item.image.height)/CGFloat(item.image.width))
                                    .overlay{GeometryReader{g in
                                        if let a=item.mark{
                                            Rectangle().stroke(Color.orange,lineWidth:2)
                                                .frame(width:a.width*g.size.width+8,height:a.height*g.size.height+8).position(x:a.midX*g.size.width,y:a.midY*g.size.height)
                                        }
                                    }}
                            }else{
                                ForEach(s.pages){item in
                                    Image(decorative:item.image,scale:1).resizable().frame(width:width,height:width*CGFloat(item.image.height)/CGFloat(item.image.width))
                                }
                            }
                        }.background(.white).shadow(color:ink.opacity(0.13),radius:9,y:4).padding(30).frame(minWidth:geo.size.width,minHeight:geo.size.height)
                    }
                }
            }
            Divider()
            HStack(spacing:14){
                Text(deck ? "\(s.pages.count) 页  ·  跳过 \(s.dup) 次重复":"\(s.pages.first?.image.width ?? 0) × \(s.height) px").font(.system(size:12,weight:.medium).monospacedDigit())
                if !deck && s.warning {Text("末帧未对齐，未拼入").foregroundStyle(.orange)}
                Spacer()
                if deck{
                    Button("前移"){s.pages.swapAt(s.index,s.index-1);s.index-=1}.disabled(s.index==0)
                    Button("后移"){s.pages.swapAt(s.index,s.index+1);s.index+=1}.disabled(s.index+1>=s.pages.count)
                    Button("移除"){let old=s.index;s.removed.append((old,s.pages.remove(at:old)));s.index=min(old,s.pages.count-1)}.disabled(s.pages.count<=1)
                    Button{if let (i,p)=s.removed.popLast(){s.pages.insert(p,at:i);s.index=i}}label:{Image(systemName:"arrow.uturn.backward")}.help("恢复移除的页面").disabled(s.removed.isEmpty)
                }
                Button{ s.zoom=max(0.25,s.zoom-0.25) }label:{Image(systemName:"minus.magnifyingglass")}
                Text("\(Int(s.zoom*100))%").monospacedDigit()
                Button{ s.zoom=min(3,s.zoom+0.25) }label:{Image(systemName:"plus.magnifyingglass")}
            }.padding(.horizontal,22).frame(height:54).background(.white)
        }.disabled(s.busy).overlay{
            if s.busy{ProgressView(s.activity).padding(24).panel()}
            if !s.notice.isEmpty {Label(s.notice,systemImage:"checkmark.circle.fill").foregroundStyle(.white).padding(16).panel(ink)}
        }
        .sheet(isPresented:$s.editing){
            EditSheet(pages:s.selectedShots){edited in
                if deck {s.pages[s.index]=edited[0]}else{s.pages=edited}
            }
        }
        .sheet(isPresented:Binding(get:{s.textResult != nil},set:{if !$0 {s.textResult=nil}})){
            TextSheet(s:s,draft:s.textResult ?? "")
        }
    }
}
struct Root:View {
    @ObservedObject var s:Session
    var body:some View {
        Group{if s.reviewing{Review(s:s)}else{Home(s:s)}}
            .foregroundStyle(ink).frame(minWidth:840,maxWidth:.infinity,minHeight:600,maxHeight:.infinity).background(base.ignoresSafeArea())
            .tint(blue).environment(\.colorScheme,.light)
            .alert("Scrolla",isPresented:Binding(get:{s.error != nil},set:{_ in s.error=nil})){Button("好"){s.error=nil}}message:{Text(s.error ?? "")}
    }
}
