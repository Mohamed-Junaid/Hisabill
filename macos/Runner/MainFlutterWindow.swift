import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Desktop POS software window defaults (minimum 1020x680, default 1240x780)
    self.minSize = NSSize(width: 1020, height: 680)
    self.setContentSize(NSSize(width: 1240, height: 780))
    self.center()
    self.title = "Hisabill"

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
