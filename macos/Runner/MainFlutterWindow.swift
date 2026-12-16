import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private let pet = CatPanel(initialWidth: 180)
  private var bridge: FlutterMethodChannel!
  private var hasPet = true
  private var configured = false

  override func awakeFromNib() {
    let vc = FlutterViewController()
    contentViewController = vc
    RegisterGeneratedPlugins(registry: vc)
    super.awakeFromNib()
    title = "喝水猫"
    styleMask = [.titled, .closable, .miniaturizable]
    isReleasedWhenClosed = false
    contentMinSize = NSSize(width: 174, height: 64)
    setContentSize(NSSize(width: 332, height: 238))
    center()
    bridge = FlutterMethodChannel(name: "drink_water_cat/desktop", binaryMessenger: vc.engine.binaryMessenger)
    pet.onOpen = { [weak self] in self?.bridge.invokeMethod("open", arguments: nil) }
    pet.onFinish = { [weak self] token in
      self?.bridge.invokeMethod("finished", arguments: token)
    }
    bridge.setMethodCallHandler { [weak self] call, result in
      guard let self = self, let args = call.arguments as? [Int], args.count == 3 else {
        result(FlutterMethodNotImplemented)
        return
      }
      let a = args[1], b = args[2]
      switch args[0] {
      case 0:
        if a == 0 { self.orderOut(nil) } else { self.presentPanel(a, b) }
      case 1:
        if let event = NSApp.currentEvent, event.type == .leftMouseDragged {
          self.performDrag(with: event)
        }
      case 2: NSSound.beep()
      case 3: NSApp.terminate(nil)
      case 4:
        self.hasPet = a & 1 != 0
        self.pet.configure(a, b)
        if !self.hasPet { self.presentPanel(174, 64) }
        else if !self.configured { self.orderOut(nil) }
        self.configured = true
      case 5: self.pet.drink(a)
      case 6: self.pet.seconds = a
      default: break
      }
      result(nil)
    }
  }

  private func presentPanel(_ width: Int, _ height: Int) {
    setContentSize(NSSize(width: width, height: height))
    setFrameOrigin(constrainFrameRect(frame, to: screen ?? NSScreen.main).origin)
    makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  override func performClose(_ sender: Any?) {
    if hasPet { orderOut(nil) } else { NSApp.terminate(nil) }
  }
}

private final class CatPanel: NSPanel {
  var onOpen: (() -> Void)?
  var onFinish: ((Int) -> Void)?
  var seconds = -1
  private var flags = 0
  private var token = 0
  private var started = -100.0
  private var wake = -100.0
  private var leave = -100.0
  private var anchor = NSPoint.zero
  private var origin = NSPoint.zero
  private var moved = false
  private let layerView = NSImageView()
  private let bowl = NSImageView()
  private let text = NSTextField(labelWithString: "")
  private var frames = [NSImage]()
  private var clock: Double { ProcessInfo.processInfo.systemUptime }

  init(initialWidth: CGFloat) {
    super.init(contentRect: NSRect(x: 0, y: 0, width: initialWidth, height: initialWidth * 0.75),
               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    backgroundColor = .clear
    isOpaque = false
    hasShadow = false
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    for view in [layerView, bowl] {
      view.imageScaling = .scaleAxesIndependently
      contentView?.addSubview(view)
    }
    text.alignment = .center
    text.textColor = NSColor(red: 0.07, green: 0.18, blue: 0.22, alpha: 1)
    contentView?.addSubview(text)
    contentView?.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    loadFrames()
    let timer = Timer(timeInterval: 1.0/30, repeats: true) { [weak self] _ in self?.render() }
    RunLoop.main.add(timer, forMode: .common)
  }

  private func loadFrames() {
    func sheet(_ name: String, _ boxes: [[Int]]) {
      let path = Bundle.main.bundlePath + "/Contents/Frameworks/App.framework/Resources/flutter_assets/art/" + name + ".png"
      let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
      for r in boxes {
        let crop = image?.cropping(to: CGRect(x: r[0], y: r[1], width: r[2], height: r[3]))
        frames.append(crop.map { NSImage(cgImage: $0, size: .zero) } ?? NSImage())
      }
    }
    sheet("poses", [[88,10,463,283],[699,7,479,286],[60,310,509,307],[674,296,496,319],
                    [94,620,453,316],[666,642,511,291],[45,943,522,304]])
    sheet("idle", [[66,74,376,406],[66,586,376,406],[546,586,376,406],[1026,586,376,406]])
    sheet("return", [[57,44,369,256],[474,24,342,286],[958,23,205,282],[133,330,193,287],
                     [463,336,285,275],[850,347,355,261],[36,649,358,255],[445,644,349,264],
                     [849,640,354,269],[61,931,288,310],[506,930,227,310],[895,931,307,305]])
    sheet("plain", [[79,70,1358,913]])
    sheet("bowl", [[1315,503,450,321]])
  }

  func configure(_ value: Int, _ width: Int) {
    flags = value
    level = flags & 8 != 0 ? .floating : .normal
    let w = CGFloat(width)
    let area = (screen ?? NSScreen.main)?.visibleFrame ?? .zero
    let saved = UserDefaults.standard.string(forKey: "petOrigin").map { NSPointFromString($0) }
    let pos = saved ?? NSPoint(x: area.maxX-w-18, y: area.minY+14)
    let x = min(max(pos.x, area.minX),area.maxX-w)
    let y = min(max(pos.y, area.minY),area.maxY-w*0.75)
    setFrame(NSRect(x: x, y: y, width: w, height: w*0.75), display: true)
    if flags & 1 == 0 { orderOut(nil) } else { orderFrontRegardless() }
    render()
  }

  override func sendEvent(_ event: NSEvent) {
    switch event.type {
    case .leftMouseDown:
      anchor = NSEvent.mouseLocation
      origin = frame.origin
      moved = false
    case .leftMouseDragged:
      let p = NSEvent.mouseLocation
      let dx = p.x - anchor.x, dy = p.y - anchor.y
      if moved || abs(dx)+abs(dy) > 3 {
        moved = true
        setFrameOrigin(NSPoint(x: origin.x+dx, y: origin.y+dy))
      }
    case .leftMouseUp:
      if moved { UserDefaults.standard.set(NSStringFromPoint(frame.origin), forKey:"petOrigin") }
      else { onOpen?() }
    case .rightMouseUp: drink(0)
    default: super.sendEvent(event)
    }
  }

  override func mouseEntered(with event: NSEvent) {
    if flags & 2 != 0 {
      if clock-leave > 5 { wake = clock }
      leave = .infinity
    }
  }
  override func mouseExited(with event: NSEvent) { leave = clock }

  func drink(_ id: Int) {
    if token != 0 && id == 0 { return }
    token = id
    started = clock
    wake = -100
    leave = -100
  }

  private func render() {
    let d = clock-started
    if !isVisible && token == 0 { return }
    let scale = frame.width/200
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
      NSRect(x: x*scale, y: y*scale, width: w*scale, height: h*scale)
    }
    let awake = clock-wake
    var i = 0
    var box = rect(2,9,137,85)
    if d < 2.24 || (d >= 22.6 && clock-leave < 5 && flags & 2 != 0) {
      let t = d < 2.24 ? d : awake
      i = t < 0.5 ? 1 : t < 1.4 ? 2 : t < 1.8 ? 3 : t < 2.24 ? 4 : 7
      box = i == 7 ? rect(28,9,94,101) : rect(2,9,137,94)
      let a = t.truncatingRemainder(dividingBy: 19.7)
      if i == 7 && a > 3 && a < 6.5 {
        i = a < 3.4 || a > 6.1 ? 8 : a < 4.8 ? 9 : 10
      }
    } else if d < 18.1 {
      let f = min(1, (d-2.24)/0.56)
      i = d < 2.8 || d >= 17.8 ? 5 : 6
      let sip = i == 6 ? 1.5 * pow(sin(d*8),2) : 0
      box = rect(3+37*f,9+7*f,i == 5 ? 146 : 151,i == 5 ? 88 : 95-sip)
    } else if d < 21.3 {
      let t = (d-18.1)/0.16
      let k = [0,1,2,3,2,4,4,5,7,6,8,5,7,6,8,9,9,10,11,11][min(19,Int(t))]
      let angle = 2*Double.pi*(0.105+t/25)
      let w = [139.0,119,73,71,99,123,123,120,120,96,79,107][k]
      i = 11+k
      box = rect(91+35*sin(angle)-w/2,27-18*cos(angle),w,96)
    } else if d < 22.46 {
      i = d < 21.8 ? 4 : d < 22.05 ? 3 : 1
    }
    layerView.image = frames[i]
    layerView.frame = box
    let showCounter = flags & 16 != 0 && seconds >= -1
    bowl.image = frames[showCounter ? 23 : 24]
    bowl.frame = rect(143,7,56,36)
    text.isHidden = !showCounter
    text.frame = rect(144,10,54,18)
    text.font = .monospacedDigitSystemFont(ofSize: (seconds > 0 ? 13 : 11)*scale, weight: .semibold)
    let label = seconds == 0 ? "喝水啦" : "已暂停"
    text.stringValue = seconds > 0 ? String(format:"%02d:%02d",seconds/60,seconds%60) : label
    if d >= 22.6 && token != 0 {
      let done = token
      token = 0
      displayIfNeeded()
      onFinish?(done)
    }
  }
}
