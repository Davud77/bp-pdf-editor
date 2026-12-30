// SPDX-License-Identifier: AGPL-3.0-only
// Compiled only by verify_native.sh --local. No original filename reaches the editor.
@MainActor
private func checkLocalPDF(root: URL) throws {
    let source = root.appendingPathComponent("input.pdf")
    let output = root.appendingPathComponent("edited.pdf")
    let suite = "BotPlusLocal-" + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let manager = DocumentManager(recent: RecentPDFStore(defaults: defaults))
    func requireCheck(_ ok: Bool) throws {
        if !ok { throw PDFSourceError.document }
    }
    var failed: [String] = []
    var currentStage = ""
    func stage(_ name: String) throws {
        currentStage = name
        try name.write(to: root.appendingPathComponent("stage"), atomically: true, encoding: .utf8)
    }
    try stage("open")
    manager.open(source)
    guard let item = manager.selected, item.document.pageCount > 0, !item.document.isLocked,
          let page = item.document.page(at: 0) else { throw PDFSourceError.document }
    manager.open(source)
    try requireCheck(manager.documents.count == 1 && manager.selected?.id == item.id)
    let data = try manager.serializedData(item)
    try requireCheck(data == Data(contentsOf: source))
    try stage("pages")
    for index in 0..<item.document.pageCount {
        guard let current = item.document.page(at: index) else { throw PDFSourceError.document }
        let box = current.bounds(for: .mediaBox)
        try requireCheck(!box.isEmpty && box.width.isFinite && box.height.isFinite)
    }
    try requireCheck(page.thumbnail(of: CGSize(width: 128,height: 128),for: .cropBox).isValid)
    let box = page.bounds(for: .mediaBox)
    let rect = CGRect(x: box.midX,y: box.midY,width: 20,height: 16)
    do {
        try stage("extract-reorder")
        let order = item.document.pageCount > 1 ? [item.document.pageCount-1,0] : [0]
        let subset = try PDFSubsetBuilder.build(item.document,indices: order)
        guard let extracted = PDFDocument(data: subset),extracted.pageCount == order.count else {
            throw PDFSourceError.document
        }
        for (i,original) in order.enumerated() {
            guard let a = extracted.page(at: i)?.bounds(for: .mediaBox),
                  let b = item.document.page(at: original)?.bounds(for: .mediaBox) else { throw PDFSourceError.page }
            // Decimal coordinates can be rounded by the PDF writer.
            try requireCheck([a.minX-b.minX,a.minY-b.minY,a.maxX-b.maxX,a.maxY-b.maxY].allSatisfy { abs($0) < 0.01 })
        }
        try stage("rotate")
        guard let rotated = extracted.page(at: 0) else { throw PDFSourceError.document }
        let expected = (rotated.rotation+90)%360
        rotated.rotation = expected
        let rotatedData = try PDFDocumentSerializer.data(extracted)
        try requireCheck(PDFDocument(data: rotatedData)?.page(at: 0)?.rotation == expected)
    } catch { failed.append(currentStage) }
    do {
        try stage("annotation")
        manager.recordUndo(item,group: "local-square")
        let marker = UUID().uuidString
        let square = PDFAnnotation(bounds: rect,forType: .square,withProperties: nil)
        square.contents = marker
        page.addAnnotation(square)
        manager.send(.refresh)
        try PDFDocumentSerializer.write(try manager.serializedData(item),to: output)
        guard let saved = PDFDocument(url: output), saved.pageCount == item.document.pageCount,
              let first = saved.page(at: 0) else { throw PDFSourceError.document }
        try requireCheck(first.annotations.contains { $0.contents == marker })
        try stage("undo")
        manager.undoDocument(redo: false)
        try requireCheck(item.document.page(at: 0)?.annotations.contains { $0.contents == marker } == false)
        try stage("redo")
        manager.undoDocument(redo: true)
        try requireCheck(item.document.page(at: 0)?.annotations.contains { $0.contents == marker } == true)
    } catch { failed.append(currentStage) }
    do {
        try stage("text")
        let point = CGPoint(x: box.midX,y: box.midY)
        let adding = try PDFSourceSession.adding(data: data,pageIndex: 0,point: point,fontSize: 9,color: .black)
        let inserted = try adding.applying(text: "BPtest733",fontSize: 9,color: .black)
        try stage("replace-text")
        guard let block = try PDFSourceSession.blocks(data: inserted,pageIndex: 0).first(where: {
            $0.snapshot.text.contains("BPtest733")
        }) else { throw PDFSourceError.document }
        let session = try PDFSourceSession.editing(data: inserted,pageIndex: 0,point: block.point)
        try requireCheck(session.snapshot.text.contains("BPtest733"))
        let replacement = session.snapshot.text.replacingOccurrences(of: "BPtest733",with: "BPtest734")
        let text = try session.applying(text: replacement,fontSize: 9,color: .blue)
        let content = try PDFSourceTextReader.pages(data: text).first ?? ""
        try requireCheck(content.contains("BPtest734") && !content.contains("BPtest733"))
        try stage("image")
        func bitmap(_ width: Int) throws -> CGImage {
            guard let ctx = CGContext(data: nil,width: width,height: 13,bitsPerComponent: 8,bytesPerRow: width*4,
                                      space: CGColorSpaceCreateDeviceRGB(),bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw PDFSourceError.document }
            ctx.setFillColor(NSColor.blue.cgColor)
            ctx.fill(CGRect(x: 0,y: 0,width: width,height: 13))
            guard let image = ctx.makeImage() else { throw PDFSourceError.document }
            return image
        }
        let withImage = try PDFSourceSession.insertingImage(data: text,pageIndex: 0,image: bitmap(17),bounds: rect)
        let editor = try PDFContentSession(data: withImage,pageIndex: 0)
        guard let image = editor.objects.last(where: { $0.pixelSize == CGSize(width: 17,height: 13) })
        else { throw PDFSourceError.document }
        let changed = try editor.applying(index: image.index,bounds: image.bounds.offsetBy(dx: 3,dy: 2),
                                          rotation: 0,image: bitmap(23))
        try stage("reopen")
        try PDFDocumentSerializer.write(changed,to: output)
        let reopened = try Data(contentsOf: output)
        try requireCheck(PDFDocument(url: output)?.pageCount == item.document.pageCount)
        let objects = try PDFContentSession(data: reopened,pageIndex: 0).objects
        try requireCheck(objects.contains { $0.pixelSize == CGSize(width: 23,height: 13) &&
            abs($0.bounds.midX - image.bounds.midX - 3) < 0.1 })
        try requireCheck(try PDFSourceTextReader.pages(data: reopened).first?.contains("BPtest734") == true)
        try stage("delete-image")
        let cleanup = try PDFContentSession(data: reopened,pageIndex: 0)
        guard let target = cleanup.objects.last(where: { $0.pixelSize == CGSize(width: 23,height: 13) })
        else { throw PDFSourceError.document }
        let removed = try cleanup.applying(index: target.index,bounds: target.bounds,rotation: 0,delete: true)
        let remaining = try PDFContentSession(data: removed,pageIndex: 0).objects
        try requireCheck(remaining.filter { $0.kind == "image" }.count + 1 ==
                         objects.filter { $0.kind == "image" }.count)
    } catch { failed.append(currentStage) }
    try stage("original")
    try requireCheck(try Data(contentsOf: source) == data)
    if !failed.isEmpty {
        try stage(failed.joined(separator: ","))
        throw PDFSourceError.document
    }
}
