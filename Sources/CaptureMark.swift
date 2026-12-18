import AppKit

/// Top-left origin, 18-point grid. Keep the four corners separate so the
/// silhouette remains a viewfinder even when reduced to a menu bar glyph.
enum CaptureMark {
    static func path(compact: Bool) -> CGPath {
        let p = CGMutablePath()
        let edge:CGFloat = compact ? 2 : 1.8
        let turn:CGFloat = compact ? 4.2 : 4.45
        let tip:CGFloat = compact ? 5.4 : 5.55
        for i in 0..<4 {
            let t = CGAffineTransform(translationX:9,y:9)
                .rotated(by:CGFloat(i) * .pi/2).translatedBy(x:-9,y:-9)
            p.move(to:CGPoint(x:edge,y:tip),transform:t)
            p.addLine(to:CGPoint(x:edge,y:turn),transform:t)
            p.addArc(tangent1End:CGPoint(x:edge,y:edge),tangent2End:CGPoint(x:turn,y:edge),radius:turn-edge,transform:t)
            p.addLine(to:CGPoint(x:tip,y:edge),transform:t)
        }
        p.move(to:CGPoint(x:9,y:compact ? 4.6:4.75))
        p.addLine(to:CGPoint(x:9,y:12.8))
        p.move(to:CGPoint(x:5.85,y:9.85))
        p.addLine(to:CGPoint(x:9,y:13))
        p.addLine(to:CGPoint(x:12.15,y:9.85))
        return p
    }

    static func draw(_ c:CGContext, in box:CGRect, color:CGColor, compact:Bool) {
        c.saveGState()
        c.translateBy(x:box.minX,y:box.minY)
        c.scaleBy(x:box.width/18,y:box.height/18)
        c.setStrokeColor(color)
        c.setLineWidth(compact ? 1.95 : 2.12)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        c.addPath(path(compact:compact))
        c.strokePath()
        c.restoreGState()
    }

    static let menu:NSImage = {
        let icon=NSImage(size:NSSize(width:18,height:18),flipped:false){ bounds in
            guard let c=NSGraphicsContext.current?.cgContext else{return false}
            c.saveGState()
            c.translateBy(x:0,y:bounds.height)
            c.scaleBy(x:1,y:-1)
            draw(c,in:bounds,color:CGColor(gray:0,alpha:1),compact:true)
            c.restoreGState()
            return true
        }
        icon.isTemplate=true
        icon.accessibilityDescription="Scrolla"
        return icon
    }()
}
