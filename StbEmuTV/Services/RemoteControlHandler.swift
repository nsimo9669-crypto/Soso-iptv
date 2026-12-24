import Foundation
import UIKit

final class RemoteControlHandler: NSObject {

    enum ColorButton {
        case red, green, yellow, blue, none
    }

    enum Action {
        case select, back, menu, info, play, pause, stop, record
        case volumeUp, volumeDown, mute
        case channelUp, channelDown
        case fastForward, rewind, stepForward, stepBack
        case number(Int)
        case colorButton(ColorButton)
        case navigation(NavigationDirection)
        case none
    }

    enum NavigationDirection {
        case up, down, left, right, enter, exit
    }

    var onAction: ((Action) -> Void)?

    override init() { super.init() }

    func trigger(_ action: Action) { onAction?(action) }

    func handleColorButton(_ color: ColorButton) { trigger(.colorButton(color)) }

    func handleNavigation(_ direction: NavigationDirection) { trigger(.navigation(direction)) }

    func handleNumber(_ number: Int) {
        guard (0...9).contains(number) else { return }
        trigger(.number(number))
    }
}
