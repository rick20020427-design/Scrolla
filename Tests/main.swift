import AppKit
import PDFKit
let out=URL(fileURLWithPath:CommandLine.arguments[1])
let w=1060,h=4100
let c=canvas(w,h)!
c.setFillColor(CGColor(gray:1,alpha:1));c.fill(CGRect(x:0,y:0,width:w,height:h))
NSGraphicsContext.current=NSGraphicsContext(cgContext:c,flipped:false)
for row in 0..<100 {
    let line=String(format:"%03d     TEST ROW    %04d        SCROLLA    %06d",row+1,(row*131)%1234,(row*3781)%7654)
    line.draw(at:NSPoint(x:30,y:h-39-row*41),withAttributes:[.font:NSFont.monospacedDigitSystemFont(ofSize:27,weight:.semibold),.foregroundColor:NSColor.black])
}
let source=c.makeImage()!
let r=Engine(.roll)
for top in [0,0,39,246,395,708,797,1110,1474,1666,2100,2470,2700,2900,3300] {
    let image=strip(source,top,800)!
    r.receive(image,time:0)
    let n=r.shots.reduce(0){$0+$1.image.height}
    print("scroll",top,n,r.status)
    precondition(n==top+800,"scroll failed \(top) got \(n)")
}
let imgURL=out.appendingPathComponent("scroll.png")
try writeDocument(r.shots,mode:.roll,url:imgURL,png:true)
let decoded=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(imgURL as CFURL,nil)!,0,nil)!
precondition(Raster(decoded,roll:false)!.diff(Raster(source,roll:false)!).0==0)
let url=out.appendingPathComponent("scroll.pdf")
try writeDocument(r.shots,mode:.roll,url:url)
precondition(PDFDocument(url:url)!.pageCount==3)
let d=Engine(.deck)
let one=strip(source,0,800)!
c.setFillColor(CGColor(gray:0,alpha:1));c.fill(CGRect(x:930,y:h-106,width:9,height:25))
let two=strip(c.makeImage()!,0,800)!
for (idx,page) in [one,two,one].enumerated(){
    d.receive(page,time:Double(idx));d.receive(page,time:Double(idx)+0.4)
}
precondition(d.shots.count==2 && d.duplicates==1 && d.shots.last!.mark != nil)
let pdf=out.appendingPathComponent("deck.pdf")
try writeDocument(d.shots,mode:.deck,url:pdf)
precondition(PDFDocument(url:pdf)!.pageCount==2)
print("PASS PNG reassembly, PDF pages, local changes, historical duplicates")
let test=Engine(.deck)
test.receive(one,time:0)
test.receive(two,time:0.09)
test.receive(one,time:0.18)
precondition(test.shots.isEmpty)
test.receive(one,time:0.53)
precondition(test.shots.count==1)
test.receive(one,time:0.54,manual:true)
precondition(test.shots.count==2)
let repeated=canvas(500,900)!
repeated.setFillColor(CGColor(gray:1,alpha:1));repeated.fill(CGRect(x:0,y:0,width:500,height:900))
repeated.setFillColor(CGColor(gray:0,alpha:1))
for i in 0..<45 {repeated.fill(CGRect(x:20,y:i*20,width:460,height:4))}
let same=repeated.makeImage()!
let rolls=Engine(.roll)
rolls.receive(strip(same,0,700)!,time:0)
rolls.receive(strip(same,51,700)!,time:1)
precondition(rolls.warning && rolls.shots.count==1)
let read=PDFDocument(url:url)!
let merged=canvas(w,h)!
var off=0
for i in 0..<read.pageCount {
    let page=read.page(at:i)!.pageRef!
    let box=page.getBoxRect(.mediaBox)
    off+=Int(box.height)
    merged.saveGState()
    merged.clip(to:CGRect(x:0,y:h-off,width:w,height:Int(box.height)))
    merged.translateBy(x:0,y:CGFloat(h-off))
    merged.drawPDFPage(page)
    merged.restoreGState()
}
precondition(off==h)
let pixels=Raster(merged.makeImage()!,roll:false)!.diff(Raster(source,roll:false)!).0
print("PDF roundtrip pixel differences >9",pixels)
precondition(pixels==0)
print("PASS stable transitions, forced page, ambiguous repeated rows, PDF roundtrip")
testTrajectories(source)
let slow=Engine(.roll)
for y in 0...128 {slow.receive(strip(source,y,800)!,time:Double(y)/30)}
precondition(slow.shots.count<60 && slow.shots.reduce(0){$0+$1.image.height}==928)
var sy=0
for shot in slow.shots {
    let ref=strip(source,sy,shot.image.height)!
    precondition(Raster(ref,roll:false)!.diff(Raster(shot.image,roll:false)!).0==0)
    sy+=shot.image.height
}
let single=Engine(.single)
single.receive(one,time:0)
single.receive(two,time:1)
precondition(single.shots.count==1)
let singleURL=out.appendingPathComponent("single.pdf")
try writeDocument(single.shots,mode:.single,url:singleURL)
precondition(PDFDocument(url:singleURL)!.pageCount==1)
print("PASS micro-scroll compaction and single shot")
