import AppKit
import ImageIO

func rgb(_ hex:UInt32,_ alpha:CGFloat=1)->CGColor {
    CGColor(srgbRed:CGFloat((hex>>16)&255)/255, green:CGFloat((hex>>8)&255)/255, blue:CGFloat(hex&255)/255,alpha:alpha)
}
let dir=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
func png(_ name:String,_ width:Int,_ height:Int,_ paint:(CGContext)->Void) {
    let c=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x:0,y:CGFloat(height));c.scaleBy(x:1,y:-1)
    paint(c)
    let dst=CGImageDestinationCreateWithURL(dir.appendingPathComponent(name+".png") as CFURL,"public.png" as CFString,1,nil)!
    CGImageDestinationAddImage(dst,c.makeImage()!,nil)
    precondition(CGImageDestinationFinalize(dst))
}
func tile(_ c:CGContext,box:CGRect) {
    c.saveGState()
    defer {c.restoreGState()}
    let scale=box.width/1024
    c.translateBy(x:box.minX,y:box.minY);c.scaleBy(x:scale,y:scale)
    // A continuous corner with straight centre sections, built in four quadrants.
    let base=CGMutablePath()
    for i in 0..<4 {
        let t=CGAffineTransform(translationX:512,y:512).rotated(by:CGFloat(i) * .pi/2)
        if i==0 {base.move(to:CGPoint(x:0,y:-412),transform:t)}
        base.addLine(to:CGPoint(x:136,y:-412),transform:t)
        base.addCurve(to:CGPoint(x:360,y:-360),control1:CGPoint(x:260,y:-412),control2:CGPoint(x:315,y:-405),transform:t)
        base.addCurve(to:CGPoint(x:412,y:-136),control1:CGPoint(x:405,y:-315),control2:CGPoint(x:412,y:-260),transform:t)
        base.addLine(to:CGPoint(x:412,y:0),transform:t)
    }
    base.closeSubpath()
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-13*scale),blur:24*scale,color:rgb(0x001842,0.28))
    c.addPath(base);c.setFillColor(rgb(0x2856ed));c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(base);c.clip()
    let space=CGColorSpace(name:CGColorSpace.sRGB)!
    let fill=CGGradient(colorsSpace:space,colors:[rgb(0x16bcf8),rgb(0x176bf6),rgb(0x3936dc)] as CFArray,locations:[0,0.52,1])!
    c.drawLinearGradient(fill,start:CGPoint(x:280,y:94),end:CGPoint(x:717,y:938),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    let light=CGGradient(colorsSpace:space,colors:[rgb(0x94fffb,0.36),rgb(0x82e9ff,0)] as CFArray,locations:nil)!
    c.drawRadialGradient(light,startCenter:CGPoint(x:170,y:55),startRadius:0,endCenter:CGPoint(x:170,y:55),endRadius:635,options:[])
    c.addPath(base);c.setLineWidth(10);c.setStrokeColor(rgb(0xffffff,0.24));c.strokePath()
    c.restoreGState()
    let side:CGFloat=box.width<48 ? 678:635
    let rect=CGRect(x:512-side/2,y:512-side/2,width:side,height:side)
    c.beginTransparencyLayer(auxiliaryInfo:nil)
    c.setShadow(offset:CGSize(width:0,height:-10*scale),blur:13*scale,color:rgb(0x001264,0.24))
    CaptureMark.draw(c,in:rect,color:rgb(0xffffff),compact:box.width<48)
    c.endTransparencyLayer()
}
for n in [16,32,128,256,512] {
    for k in [1,2] {
        let pixels=n*k
        png("icon_\(n)x\(n)"+(k==2 ? "@2x":""),pixels,pixels) { c in
            tile(c,box:CGRect(x:0,y:0,width:pixels,height:pixels))
        }
    }
}
if CommandLine.arguments.contains("--preview") {
    png("../preview",720,304) { c in
        c.setFillColor(rgb(0xf1f4fa));c.fill(CGRect(x:0,y:0,width:720,height:304))
        tile(c,box:CGRect(x:10,y:8,width:288,height:288))
        for i in 0...1 {
            let box=CGRect(x:327,y:65+i*101,width:346,height:73)
            c.setFillColor(rgb(i==0 ? 0x14171f:0xffffff))
            c.addPath(CGPath(roundedRect:box,cornerWidth:17,cornerHeight:17,transform:nil));c.fillPath()
            for (j,d) in [36,28,18].enumerated(){
                let side=CGFloat(d)
                CaptureMark.draw(c,in:CGRect(x:CGFloat(396+j*104)-side/2,y:floor(box.midY-side/2),width:side,height:side),color:rgb(i==0 ? 0xffffff:0x171920),compact:true)
            }
        }
    }
    for k in 1...2 {
        png("../template-\(k)x",18*k,18*k) { c in
            c.scaleBy(x:CGFloat(k),y:CGFloat(k))
            let gc=NSGraphicsContext(cgContext:c,flipped:true)
            NSGraphicsContext.current=gc
            CaptureMark.menu.draw(in:CGRect(x:0,y:0,width:18,height:18),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
            NSGraphicsContext.current=nil
        }
    }
}
