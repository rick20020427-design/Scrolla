import AppKit
import ImageIO
import UniformTypeIdentifiers

enum Mode: String, CaseIterable {
    case roll = "滚动长截图", deck = "幻灯片采集", single = "区域截图"
    var icon:String { self == .roll ? "arrow.up.and.down" : self == .single ? "viewfinder" : "rectangle.on.rectangle" }
}

struct Shot:Identifiable {
    let id = UUID()
    let image:CGImage
    var detail:String = ""
    var mark:CGRect? = nil
    var size:Int { image.bytesPerRow * image.height }
}
func canvas(_ w:Int,_ h:Int) -> CGContext? {
    CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name: CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)
}
// Source coordinates are always top-left pixels. Redraw so strips do not retain a full parent frame.
func strip(_ image:CGImage, _ top:Int, _ height:Int) -> CGImage? {
    let w=image.width
    guard let s=image.cropping(to:CGRect(x:0,y:top,width:w,height:height)),let c=canvas(w,height) else{return nil}
    c.draw(s,in:CGRect(x:0,y:0,width:w,height:height))
    return c.makeImage()
}

struct Raster {
    let w:Int, h:Int
    var rgb:[UInt8]
    init?(_ im:CGImage, roll:Bool) {
        w = min(im.width,roll ? 144 : 1200)
        h = roll ? im.height : max(1,w*im.height/im.width)
        guard let c=canvas(w,h),let ptr=c.data else{return nil}
        c.interpolationQuality = .medium
        c.draw(im,in:CGRect(x:0,y:0,width:w,height:h))
        rgb=Array(UnsafeBufferPointer(start:ptr.assumingMemoryBound(to:UInt8.self),count:4*w*h))
    }
    func diff(_ b:Raster) -> (Int, CGRect) {
        if w != b.w || h != b.h {return (w*h,.zero)}
        var x1=w,x2=0,y1=h,y2=0,n=0
        for i in stride(from:0,to:rgb.count,by:4) {
            if abs(Int(rgb[i])-Int(b.rgb[i])) > 9 || abs(Int(rgb[i+1])-Int(b.rgb[i+1])) > 9 || abs(Int(rgb[i+2])-Int(b.rgb[i+2])) > 9 {
                let x=(i/4)%w,y=i/(4*w)
                x1=min(x1,x);x2=max(x2,x);y1=min(y1,y);y2=max(y2,y);n+=1
            }
        }
        if n==0{return(0,.zero)}
        return(n,CGRect(x:CGFloat(x1)/CGFloat(w),y:CGFloat(y1)/CGFloat(h),width:CGFloat(x2-x1+1)/CGFloat(w),height:CGFloat(y2-y1+1)/CGFloat(h)))
    }
}

// Each sample retains vertical resolution. Row summaries narrow the search before
// checking the actual texture. A blank margin must never count as evidence.
struct ScrollFrame {
    let pixels:Raster
    let signatures:[Int]
    let detail:[Int]
    let ordered:[Int]
    let sourceWidth:Int
    let native:[UInt8]
    init(_ r:Raster, image:CGImage) {
        let width=image.width
        var plane=[UInt8](repeating:0,count:width*image.height)
        plane.withUnsafeMutableBytes { buffer in
            let gc=CGContext(data:buffer.baseAddress,width:width,height:image.height,bitsPerComponent:8,bytesPerRow:width,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue)
            gc?.draw(image,in:CGRect(x:0,y:0,width:width,height:image.height))
        }
        native=plane
        pixels=r;sourceWidth=width
        let w=r.w,h=r.h, span=(w-8)/16
        var rows=[Int](repeating:0,count:16*h)
        var energy=[Int](repeating:0,count:h)
        for y in 0..<h {
            for col in 0..<16 {
                let x0=(w-span*16)/2+col*span
                var sum=0
                for x in x0..<(x0+span) {
                    let i=(y*w+x)*4
                    sum += Int(r.rgb[i])+2*Int(r.rgb[i+1])+Int(r.rgb[i+2])
                }
                let i=16*y+col
                rows[i]=sum/max(1,4*span)
                if y>=2 {energy[y]+=abs(rows[i]-rows[i-32])}
            }
        }
        signatures=rows;detail=energy
        // One strong feature per band. Keep them in scan order for binary search.
        var features=[Int]()
        for start in stride(from:2,to:h,by:7) {
            if let y=(start..<min(start+7,h)).max(by:{energy[$0]<energy[$1]}),energy[y]>24 {features.append(y)}
        }
        ordered=features
    }
    // Validate at native resolution. Even one altered digit can distinguish
    // successive rows. A small global horizontal shift is allowed, local
    // substitutions are not. Ignore thin edge bands such as scroll indicators.
    private func confirms(_ b:ScrollFrame,_ dy:Int)->Bool {
        let w=sourceWidth,h=pixels.h
        let margin=max(4,h/80),inset=max(6,w/35)
        let lo=max(0,dy)+margin,hi=min(h,h+dy)-margin
        let step=max(1,(hi-lo)/320)
        for dx in [0,-1,1,-2,2,-3,3,-4,4] {
            var signal=0,residual=0,active=0,first=hi,last=lo
            for y in stride(from:lo,to:hi,by:step) {
                let row=y*w,other=(y-dy)*w+dx
                var e=0,g=0
                for x in stride(from:inset,to:w-inset,by:max(1,w/360)) {
                    let p=row+x,q=other+x
                    let a=Int(native[p]),c=Int(b.native[q])
                    e+=max(0,abs(a-c)-7)
                    g+=max(0,abs(a-Int(native[p-2*w]))-6)
                    g+=max(0,abs(c-Int(b.native[q-2*w]))-6)
                }
                if g>120 {active+=1; first=min(y,first);last=y}
                signal+=g;residual+=e
            }
            if active>=4 && last-first>=min(40,(hi-lo)/3) && signal>1500 && residual*100<signal*9 {return true}
        }
        return false
    }
    func offset(to b:ScrollFrame)->Int? {
        let h=pixels.h,w=pixels.w
        guard b.pixels.h==h,b.pixels.w==w,w>=32,h>=80 else{return nil}
        if pixels.rgb==b.pixels.rgb{return 0}
        let margin=max(5,h/50)
        let limit=h-max(60,h/6)
        var scores=[(dy:Int,score:Double)]()
        var lower=0,upper=0
        // Moving the window upwards or downwards shifts the bounds monotonically.
        for dy in -limit...limit {
            let lo=max(0,dy)+margin,hi=min(h,h+dy)-margin
            while lower<ordered.count && ordered[lower]<lo { lower+=1 }
            while upper<ordered.count && ordered[upper]<hi { upper+=1 }
            let count=upper-lower
            if count<3 || ordered[upper-1]-ordered[lower]<18 {continue}
            let n=min(30,count)
            var cost=0,signal=0
            for k in 0..<n {
                let y=ordered[lower+k*(count-1)/(n-1)]
                let m=y*16,t=(y-dy)*16
                var d=0
                for j in 0..<16 {d+=abs(signatures[m+j]-b.signatures[t+j])}
                cost+=min(d,detail[y]*2)
                signal+=detail[y]
            }
            if cost<=signal {scores.append((dy,Double(cost)/Double(signal)))}
        }
        scores.sort{$0.score<$1.score}
        guard let first=scores.first else{return nil}
        var verified=[(dy:Int,score:Double)]()
        for (dy,coarse) in scores.prefix(14) {
            if coarse>first.score+0.42 {break}
            let lo=max(0,dy)+margin,hi=min(h,h+dy)-margin
            // Compare both images, including newly appearing text. Estimate a
            // small horizontal drift on detail rows; never rescale vertical offsets.
            let a=pixels.rgb,c=b.pixels.rgb
            let step=max(1,(hi-lo)/400)
            let maxX=min(4,max(1,Int(ceil(3*Double(w)/Double(sourceWidth)))))
            var best=Double.infinity
            for dx in [0]+(1...maxX).flatMap({[-$0,$0]}) {
                var err=0,contrast=0,support=0
                for y in stride(from:lo,to:hi,by:step) {
                    if detail[y]+b.detail[y-dy]<12 && y%5 != 0 {continue}
                    let base=y*w,other=(y-dy)*w+dx
                    var e=0,g=0
                    for x in stride(from:5,to:w-5,by:2) {
                        let p=(base+x)*4,q=(other+x)*4
                        let av=Int(a[p])+Int(a[p+1])+Int(a[p+2])
                        let bv=Int(c[q])+Int(c[q+1])+Int(c[q+2])
                        let up=p-8*w,down=q-8*w
                        let ua=Int(a[up])+Int(a[up+1])+Int(a[up+2])
                        let ub=Int(c[down])+Int(c[down+1])+Int(c[down+2])
                        e+=max(0,abs(av-bv)-6)
                        g+=abs(av-ua)+abs(bv-ub)
                    }
                    if g>100 && e*2<g {support+=1}
                    err+=e;contrast+=g
                }
                if support>=3 && contrast>1200 {
                    best=min(best,Double(err)/Double(contrast))
                }
                if best<0.035 {break}
            }
            if best<0.36 {verified.append((dy,best+coarse*0.14))}
            if verified.count==1 && verified[0].score==0 && coarse>0.04 {break}
        }
        verified.sort{$0.score<$1.score}
        guard let winner=verified.first else{return nil}
        // Adjacent pixels can tie on subpixel PDF rendering. Distant ties are
        // periodic rows and cannot safely be disambiguated by velocity.
        if let runner=verified.dropFirst().first(where:{abs($0.dy-winner.dy)>1}),
           runner.score<=winner.score*1.12+0.003 {return nil}
        return confirms(b,winner.dy) ? winner.dy:nil
    }
}

class Engine {
    let mode:Mode
    var shots=[Shot]()
    var status="等待画面", warning=false, duplicates=0
    var last:Raster?, candidate:Raster?, since:Double=0
    var evaluated=false, seen=Set<UInt64>()
    var delay=0.32
    var stableDigest:UInt64?
    func digest(_ im:CGImage)->UInt64 {
        // Keep small changes that vanish in the downsampled preview.
        guard let data=im.dataProvider?.data,let ptr=CFDataGetBytePtr(data) else{return 0}
        let row=min(im.bytesPerRow,(im.width*im.bitsPerPixel+7)/8)
        var fp:UInt64=14695981039346656037
        for y in 0..<im.height {
            let off=y*im.bytesPerRow
            for x in 0..<row {fp=(fp ^ UInt64(ptr[off+x])) &* 1099511628211}
        }
        return fp
    }
    var full:Bool {shots.reduce(0){$0+$1.size} > 440*1024*1024 || shots.count>=800}
    init(_ mode:Mode){self.mode=mode}
    // Frontier = document position of the last committed viewport. The
    // current view can move in either direction without shortening the output.
    private var frontier:ScrollFrame?
    private var backtrack:[(pos:Int,frame:ScrollFrame)]=[]
    private var position=0
    private var end=0
    private var lastView:ScrollFrame?
    private var missed=0
    private func scroll(_ r:Raster,_ image:CGImage) {
        if candidate?.rgb == r.rgb {return}
        candidate=r
        let current=ScrollFrame(r,image:image)
        guard let ref=frontier else {
            shots.append(Shot(image:image));frontier=current;lastView=current
            status="已准备好 · 向下滚动";return
        }
        guard r.h==ref.pixels.h else {warning=true;status="尺寸改变，请重新框选";return}
        var found:Int?
        if position != end, let prev=lastView, let dy=prev.offset(to:current), position+dy<=end {
            found=position+dy
        }
        if found==nil,let dy=ref.offset(to:current) {found=end+dy}
        if found==nil {
            for item in backtrack.reversed() {
                if let dy=item.frame.offset(to:current),item.pos+dy<=end {found=item.pos+dy;break}
            }
        }
        guard let next=found else{
            missed+=1;warning=true
            status="未接上 · 回到左侧预览附近";return
        }
        let recovered=missed>0 || position<end
        missed=0;warning=false;position=next;lastView=current
        if next<end {status="已定位 · 再向下滑 " + String(end-next) + " px 接续";return}
        if next==end {status="已接上 · 继续向下滚动";return}
        let delta=next-end
        guard delta<image.height,let part=strip(image,image.height-delta,delta) else{warning=true;status="无法添加画面";return}
        if backtrack.isEmpty || end-backtrack.last!.pos>=r.h/2 {
            backtrack.append((end,ref))
            if backtrack.count>5 {backtrack.removeFirst()}
        }
        shots.append(Shot(image:part))
        // Coalesce tiny gesture increments so a slow trackpad drag cannot
        // hit the fragment limit before it reaches the end of a document.
        if shots.count>=48,shots.count%16==0 {
            let recent=shots.suffix(16)
            let total=recent.reduce(0){$0+$1.image.height}
            if total<=1600,let c=canvas(image.width,total){
                var y=total
                for item in recent {
                    y-=item.image.height
                    c.draw(item.image,in:CGRect(x:0,y:y,width:image.width,height:item.image.height))
                }
                if let merged=c.makeImage(){shots.removeLast(16);shots.append(Shot(image:merged))}
            }
        }
        end=next;frontier=current
        status=recovered ? "已接上 · 正在拼接" : "正在拼接 · 可随时停下"
    }
    func receive(_ image:CGImage, time:Double, manual:Bool=false){
        guard !full, let r=Raster(image,roll:mode == .roll) else{return}
        if let first=shots.first, image.width != first.image.width {status="尺寸改变，请结束采集";warning=true;return}
        if mode == .roll {
            scroll(r,image)
        } else if mode == .single {
            if shots.isEmpty {shots.append(Shot(image:image))}
        } else {
            let hash=digest(image)
            if stableDigest != hash {
                stableDigest=hash
                candidate=r;since=time;evaluated=false;status="等待页面稳定";warning=false
            }
            guard manual || (!evaluated && time-since>=delay) else{return}
            evaluated=true
            if !manual && seen.contains(hash) {duplicates+=1;status="已跳过相同画面";return}
            var item=Shot(image:image,detail:manual ? "手动保留" : "")
            if let ref=last {
                let (pixels,rect)=ref.diff(r)
                if pixels*100<r.w*r.h*2 && !manual {item.detail="局部变化";if pixels>0{item.mark=rect}}
            }
            seen.insert(hash);shots.append(item);last=r
            status=item.mark==nil ? "已保存 · 可以翻页" : "微小变化 · 两页均保留"
        }
    }
}

enum SaveError:LocalizedError {
    case failed
    var errorDescription:String? {"无法创建文件。请检查磁盘空间，或改用分页 PDF。"}
}
func writeDocument(_ shots:[Shot],mode:Mode,url:URL,png:Bool=false) throws {
    guard let first=shots.first else {throw SaveError.failed}
    let w=first.image.width, h=shots.reduce(0){$0+$1.image.height}
    var list=[(CGImage,Int)](),y=0
    for s in shots{list.append((s.image,y));y+=s.image.height}
    func paint(_ ctx:CGContext,_ top:Int,_ rows:Int){
        for (im,start) in list where start<top+rows && start+im.height>top {
            ctx.draw(im,in:CGRect(x:0,y:top+rows-start-im.height,width:im.width,height:im.height))
        }
    }
    let data=NSMutableData()
    if png {
        guard w*h<=90000000,h<=65000,let c=canvas(w,h),let dest=CGImageDestinationCreateWithData(data,UTType.png.identifier as CFString,1,nil) else{throw SaveError.failed}
        paint(c,0,h)
        guard let image=c.makeImage() else{throw SaveError.failed}
        CGImageDestinationAddImage(dest,image,nil)
        guard CGImageDestinationFinalize(dest) else{throw SaveError.failed}
    } else {
        guard let writer=CGDataConsumer(data:data as CFMutableData),let ctx=CGContext(consumer:writer,mediaBox:nil,nil) else{throw SaveError.failed}
        var top=0,i=0
        // Prefer a quiet row near the page end so the PDF split avoids cutting text.
        func cut(_ goal:Int) ->Int{
            let start=goal-min(150,goal/6)
            guard start<goal,let block=canvas(w,goal-start) else{return goal}
            paint(block,start,goal-start)
            guard let pixels=block.data?.assumingMemoryBound(to:UInt8.self) else{return goal}
            var run=0
            for y in (0..<(goal-start)).reversed(){
                var nonwhite=0
                for x in stride(from:0,to:w,by:3){
                    let p=(y*w+x)*4
                    if pixels[p]<243 || pixels[p+1]<243 || pixels[p+2]<243 {nonwhite+=1}
                }
                run=nonwhite<=max(2,w/300) ? run+1 : 0
                if run>=4 {return start+y+2}
            }
            return goal
        }
        while top<h {
            let maxRows=Int(Double(w)*1.4142)
            let n=mode != .roll ? shots[i].image.height : (h-top<=maxRows ? h-top:cut(top+maxRows)-top)
            var box=CGRect(x:0,y:0,width:w,height:n)
            ctx.beginPage(mediaBox:&box);paint(ctx,top,n);ctx.endPage()
            top+=n;i+=1
        }
        ctx.closePDF()
    }
    try (data as Data).write(to:url,options:.atomic)
}
