import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    // contentViewController の設定でウィンドウのフレームが潰れるため、
    // 先に現在のフレームを退避しておく。
    let windowFrame = self.frame
    self.contentViewController = flutterViewController

    // 最小ウィンドウサイズ。棚の Cover Flow と詳細画面が崩れない下限
    // （仕様書 §5.1）。PSXVoice2MPQ と同じく minSize で制限する。
    self.minSize = NSSize(width: 720, height: 540)
    self.setFrame(windowFrame, display: true)

    // タイトルバーを透過して Flutter 側のツールバーと一体化する
    // （タイトル文字の二重表示を避ける）。
    self.styleMask.insert(.fullSizeContentView)
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.isMovableByWindowBackground = true
    self.backgroundColor = .windowBackgroundColor

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
