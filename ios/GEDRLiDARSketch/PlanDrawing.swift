import UIKit

enum PlanDrawing {
    static func draw(rooms: [Room], in rect: CGRect, context: CGContext) {
        let points = rooms.flatMap(\.points)
        guard let x0 = points.map(\.x).min(), let x1 = points.map(\.x).max(),
              let y0 = points.map(\.y).min(), let y1 = points.map(\.y).max() else { return }
        let scale = min(Double(rect.width-64)/max(x1-x0,1),Double(rect.height-64)/max(y1-y0,1))
        func p(_ point: Point) -> CGPoint {
            CGPoint(x:rect.midX+CGFloat((point.x-(x0+x1)/2)*scale),y:rect.midY+CGFloat((point.y-(y0+y1)/2)*scale))
        }
        context.saveGState(); context.clip(to:rect)
        for room in rooms {
            for floor in room.floors where floor.count >= 3 {
                context.beginPath(); context.move(to:p(floor[0]))
                floor.dropFirst().forEach { context.addLine(to:p($0)) }; context.closePath()
                context.setFillColor(UIColor(red:0.91,green:0.94,blue:0.97,alpha:1).cgColor); context.fillPath()
            }
            for wall in room.walls {
                let a = p(wall.start), b = p(wall.end)
                context.setStrokeColor(UIColor(red:0.07,green:0.16,blue:0.28,alpha:1).cgColor)
                context.setLineWidth(3); context.move(to:a); context.addLine(to:b); context.strokePath()
                for opening in wall.openings where wall.length > 0 {
                    let low = max(0,opening.offset-opening.width/2)/wall.length
                    let high = min(wall.length,opening.offset+opening.width/2)/wall.length
                    guard high > low else { continue }
                    context.setStrokeColor((opening.kind == "Window" ? UIColor.systemBlue : UIColor.systemOrange).cgColor)
                    context.setLineWidth(5)
                    context.move(to:CGPoint(x:a.x+(b.x-a.x)*low,y:a.y+(b.y-a.y)*low))
                    context.addLine(to:CGPoint(x:a.x+(b.x-a.x)*high,y:a.y+(b.y-a.y)*high)); context.strokePath()
                }
                let label = Units.dimension(wall.length)
                label.draw(at:CGPoint(x:(a.x+b.x)/2+5,y:(a.y+b.y)/2+5),withAttributes:[.font:UIFont.monospacedDigitSystemFont(ofSize:10,weight:.medium),.foregroundColor:UIColor.darkGray,.backgroundColor:UIColor.white.withAlphaComponent(0.85)])
            }
            for (index,item) in (room.contractor?.inventory ?? []).enumerated() {
                let c = p(item.center)
                context.saveGState(); context.translateBy(x:c.x,y:c.y); context.rotate(by:CGFloat(item.rotation))
                let box = CGRect(x:-item.width*scale/2,y:-item.depth*scale/2,width:item.width*scale,height:item.depth*scale)
                context.setFillColor(UIColor.lightGray.withAlphaComponent(0.25).cgColor); context.fill(box)
                context.setStrokeColor(UIColor.gray.cgColor); context.setLineWidth(1); context.stroke(box); context.restoreGState()
                "F\(index+1)".draw(at:c,withAttributes:[.font:UIFont.systemFont(ofSize:9),.foregroundColor:UIColor.darkGray])
            }
            for (index,record) in (room.contractor?.records ?? []).enumerated() {
                guard let point = record.planPoint, point.x.isFinite, point.y.isFinite else { continue }
                let c = p(point)
                context.setFillColor(UIColor.systemRed.cgColor); context.fillEllipse(in:CGRect(x:c.x-4,y:c.y-4,width:8,height:8))
                "N\(index+1)".draw(at:CGPoint(x:c.x+5,y:c.y),withAttributes:[.font:UIFont.boldSystemFont(ofSize:10),.foregroundColor:UIColor.systemRed])
            }
        }
        context.restoreGState()
    }
    static func image(rooms:[Room], size:CGSize) -> UIImage {
        UIGraphicsImageRenderer(size:size).image { renderer in
            UIColor.white.setFill(); renderer.fill(CGRect(origin:.zero,size:size))
            draw(rooms:rooms,in:CGRect(origin:.zero,size:size),context:renderer.cgContext)
        }
    }
}
