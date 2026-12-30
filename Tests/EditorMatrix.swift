// SPDX-License-Identifier: AGPL-3.0-only
@MainActor
private final class EditorMatrix {
    private var total = 0
    private var failures = 0
    private func test(_ name: String, _ body: () throws -> Bool) {
        let start = ProcessInfo.processInfo.systemUptime
        defer {
            let elapsed = (ProcessInfo.processInfo.systemUptime-start)*1000
            if elapsed >= 50 { print(String(format:"SLOW %@ %.2f ms",name,elapsed)) }
        }
        total += 1
        do {
            if try autoreleasepool(invoking: body) { return }
        } catch { print("Error in \(name): \(error)") }
        failures += 1
        print("FAIL \(name)")
    }

    private func fixture(_ width: Int, _ height: Int, _ rotation: Int, count: Int = 1) -> PDFDocument {
        let doc = PDFDocument()
        for i in 0..<count {
            let page = PDFPage()
            page.setBounds(CGRect(x: 0,y: 0,width: width+i*10,height: height),for: .mediaBox)
            page.rotation = rotation
            doc.insert(page,at: i)
        }
        return doc
    }

    func run() throws {
        for (w,h) in [(612,792),(842,595),(320,320)] {
            for angle in [0,90,180,270] {
                let id = "\(w)x\(h)/\(angle)"
                let seed = try PDFDocumentSerializer.data(fixture(w,h,angle))
                let types: [PDFAnnotationSubtype] = [.square,.circle,.text,.freeText,.stamp,.highlight,.underline,.strikeOut]
                for type in types {
                    for (x,y) in [(0,0),(w/2,h/2),(w-80,h-40)] {
                        test("annotation \(id) \(type.rawValue) \(x)") {
                            guard let doc = PDFDocument(data: seed),let page = doc.page(at: 0) else { return false }
                            let rect = CGRect(x: x,y: y,width: type == .text ? 24 : 80,height: type == .text ? 24 : 40)
                            let mark = PDFAnnotation(bounds: rect,forType: type,withProperties: nil)
                            mark.contents = "Тест №42"
                            mark.color = .systemRed
                            page.addAnnotation(mark)
                            let saved = try PDFDocumentSerializer.data(doc)
                            guard let copy = PDFDocument(data: saved),let p = copy.page(at: 0),
                                  let a = p.annotations.first(where: { $0.type == mark.type }),
                                  a.contents == mark.contents, a.bounds == rect, p.rotation == angle else { return false }
                            p.removeAnnotation(a)
                            let deleted = try PDFDocumentSerializer.data(copy)
                            return PDFDocument(data: deleted)?.page(at: 0)?.annotations.isEmpty == true
                        }
                    }
                }
                for dpi in [72,144,288] {
                    for transparent in [true,false] {
                        test("snapshot \(id) \(dpi) \(transparent)") {
                            let png = try PDFSnapshotRenderer.render(data: seed,index: 0,
                                region: CGRect(x: 20,y: 20,width: 80,height: 40),dpi: dpi,transparent: transparent)
                            guard let rep = NSBitmapImageRep(data: png) else { return false }
                            let rotated = angle % 180 != 0
                            return rep.pixelsWide == (rotated ? 40 : 80)*dpi/72 &&
                                rep.pixelsHigh == (rotated ? 80 : 40)*dpi/72
                        }
                    }
                }
                for offsets in [[0,0,0,0],[1,2,3,4],[10,0,10,0],[-1,0,0,0],[0,w,0,0],[0,0,h,1]] {
                    test("crop \(id) \(offsets)") {
                        let doc = self.fixture(w,h,angle,count: 2)
                        let values = offsets.map(Double.init)
                        let accepted = PDFPageOperations.crop(doc,indices: [0,1],left: values[0],right: values[1],
                                                              top: values[2],bottom: values[3])
                        let valid = offsets[0] >= 0 && offsets[1] < w && offsets[2] < h
                        guard accepted == valid else { return false }
                        let data = try PDFDocumentSerializer.data(doc)
                        guard let copy = PDFDocument(data: data) else { return false }
                        for i in 0...1 {
                            let box = CGRect(x: 0,y: 0,width: w+i*10,height: h)
                            let expected = valid ? CGRect(x: offsets[0],y: offsets[3],width: w+i*10-offsets[0]-offsets[1],
                                                          height: h-offsets[2]-offsets[3]) : box
                            if copy.page(at: i)?.bounds(for: .cropBox) != expected { return false }
                        }
                        return true
                    }
                }
            }
        }
        try content()
        plans()
        print("Editor matrix: \(total) cases, \(failures) failures")
        fflush(nil)
        if failures > 0 { throw PDFSourceError.document }
    }

    private func plans() {
        for count in [1,2,3,5,8,12] {
            for size in 1...count {
                test("split \(count)/\(size)") {
                    let groups = PDFPagePlan.groups(indices: Array(0..<count),size: size,starts: nil)
                    return groups.flatMap { $0 } == Array(0..<count) && groups.count == (count+size-1)/size &&
                        groups.dropLast().allSatisfy { $0.count == size }
                }
                test("reverse extraction \(count)/\(size)") {
                    let order = Array((0..<size).reversed())
                    guard PDFPagePlan.order("\(size)-1",count: count) == order else { return false }
                    let doc = self.fixture(200,300,0,count: count)
                    let data = try PDFSubsetBuilder.build(doc,indices: order)
                    guard let copy = PDFDocument(data: data),copy.pageCount == size else { return false }
                    return order.enumerated().allSatisfy { i,original in
                        copy.page(at: i)?.bounds(for: .mediaBox).width == CGFloat(200+10*original)
                    }
                }
                for end in size...count {
                    test("range \(count)/\(size)-\(end)") {
                        PDFPageRange.parse("\(end); \(size)–\(end), \(size)",count: count) == Array((size-1)..<end)
                    }
                }
            }
            for invalid in ["",",","0","-1","1-","2-1","1,,1","1.5","abc","\(count+1)","1-\(count+1)"] {
                test("invalid range \(count) \(invalid)") { PDFPageRange.parse(invalid,count: count) == nil }
            }
        }
        for mode in 1...6 {
            for width in [12,48,100] {
                test("field alignment \(mode) \(width)") {
                    let rect = CGRect(x: 100,y: 120,width: 48,height: 24)
                    let anchor = PDFAnnotation(bounds: rect,forType: .widget,withProperties: nil)
                    let field = PDFAnnotation(bounds: CGRect(x: 4,y: 6,width: width,height: width),forType: .widget,withProperties: nil)
                    PDFPageOperations.align([anchor,field],mode: mode)
                    func edges(_ r: CGRect) -> [CGFloat] { [r.minX,r.maxX,r.midX,r.maxY,r.minY,r.midY] }
                    return edges(rect)[mode-1] == edges(field.bounds)[mode-1] && anchor.bounds == rect &&
                        field.bounds.size == CGSize(width: width,height: width)
                }
            }
        }
    }

    private func content() throws {
        let seed = try PDFDocumentSerializer.data(fixture(612,792,0))
        for size: CGFloat in [8,12,18,24] {
            for x: CGFloat in [30,180,300] {
                for phrase in ["Привет","PDF 42","A&B","123.45","Тест PDF",""] {
                    test("text \(size)/\(x)/\(phrase)") {
                        let add = try PDFSourceSession.adding(data: seed,pageIndex: 0,point: CGPoint(x: x,y: 500),
                                                              fontSize: size,color: .black)
                        let input = try add.applying(text: "Original",fontSize: size,color: .black)
                        guard let block = try PDFSourceSession.blocks(data: input,pageIndex: 0).first else { return false }
                        let edit = try PDFSourceSession.editing(data: input,pageIndex: 0,point: block.point)
                        guard edit.snapshot.text == "Original" else { return false }
                        let output = try edit.applying(text: phrase,fontSize: size+1,color: .blue,width: 280)
                        let read = try PDFSourceTextReader.pages(data: output)
                        return read.count == 1 && read[0].filter { !$0.isWhitespace } == phrase.filter { !$0.isWhitespace }
                    }
                }
            }
        }
        func bitmap(_ width: Int) -> CGImage {
            let ctx = CGContext(data: nil,width: width,height: 16,bitsPerComponent: 8,bytesPerRow: width*4,
                                space: CGColorSpaceCreateDeviceRGB(),bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.setFillColor(width == 24 ? NSColor.red.cgColor : NSColor.blue.cgColor)
            ctx.fill(CGRect(x: 0,y: 0,width: width,height: 16))
            return ctx.makeImage()!
        }
        for x in [0,100,320] {
            let rect = CGRect(x: x,y: 200,width: 72,height: 48)
            let input = try PDFSourceSession.insertingImage(data: seed,pageIndex: 0,image: bitmap(24),bounds: rect)
            for degrees in [0,90,180,270] {
                for scale: CGFloat in [0.5,1,2] {
                    for replace in [false,true] {
                        test("image \(x)/\(degrees)/\(scale)/\(replace)") {
                            let edit = try PDFContentSession(data: input,pageIndex: 0)
                            guard let object = edit.objects.first(where: { $0.kind == "image" }) else { return false }
                            let target = CGRect(x: rect.minX+24,y: 320,width: 72*scale,height: 48*scale)
                            let result = try edit.applying(index: object.index,bounds: target,
                                rotation: CGFloat(degrees) * .pi/180,image: replace ? bitmap(32) : nil)
                            let copy = try PDFContentSession(data: result,pageIndex: 0)
                            guard let changed = copy.objects.first(where: { $0.kind == "image" }),
                                  changed.pixelSize == CGSize(width: replace ? 32 : 24,height: 16),
                                  abs(changed.bounds.midX-target.midX) < 0.1,
                                  abs(changed.bounds.midY-target.midY) < 0.1,
                                  abs(changed.bounds.width-(degrees%180 == 0 ? target.width : target.height)) < 0.1
                            else { return false }
                            let removed = try copy.applying(index: changed.index,bounds: changed.bounds,rotation: 0,delete: true)
                            return try PDFContentSession(data: removed,pageIndex: 0).objects.allSatisfy { $0.kind != "image" }
                        }
                    }
                }
            }
        }
    }
}
