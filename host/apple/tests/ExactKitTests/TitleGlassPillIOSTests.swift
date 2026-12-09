#if os(iOS)
import UIKit
import XCTest
@testable import ExactKit
@testable import ExactNavigation
@testable import ExactNativeViews

/// A header whose title is a glass pill (LLP 1075.003 §9.10): the bar mounts
/// the whole title — the glass capsule, the sized mark and the heading — as
/// `UINavigationItem.titleView`, rather than drawing plain words and dropping
/// the surface and the mark. `bun host/apple/build.mjs --test --ios` compiles
/// the fixture this boots.
final class TitleGlassPillIOSTests: XCTestCase {
    private var window: UIWindow?
    private var session: ExactSession?

    override func tearDown() {
        session?.destroy()
        window?.isHidden = true
        session = nil
        window = nil
        super.tearDown()
    }

    func testAPillTitleIsTheBarsTitleView() throws {
        // UIKit delivers a control's target-action only in an app with a window
        // scene, so this test runs hosted.
        guard let scene = hostedWindowScene() else {
            throw missing("scene", "the pill's title view needs a hosted window scene for UIKit to deliver its tap")
        }
        let session = try boot(scene: scene), p = session.presenter
        let nav = try XCTUnwrap(p.navigationHost.primaryNavigation)
        let route = try XCTUnwrap(nav.topViewController as? RouteController)
        let shape = try XCTUnwrap(HeaderShape.bar(of: route.node))
        let group = try XCTUnwrap(shape.group, "the heading's group is the title")
        let pill = try XCTUnwrap(group.pill, "the wrapper's glass is the title's surface")
        XCTAssertEqual(pill.material, "glass")
        XCTAssertEqual(pill.corners.first?.width ?? 0, 22, accuracy: 0.5)
        XCTAssertEqual(pill.padding, [0, 14, 0, 6])
        XCTAssertEqual(pill.gap, 8)
        let mark = try XCTUnwrap(group.avatar, "the sized image before the heading is the mark")
        XCTAssertEqual(mark.size, CGSize(width: 32, height: 32))
        XCTAssertTrue(group.titleGlyphs.isEmpty, "the mark is the avatar, not a glyph of the title's line")
        XCTAssertTrue(group.placed.contains { $0.props["testId"] == "title-mark" }, "the bar stands for the mark")
        let row = try XCTUnwrap(p.views.values.first { $0.props["testId"] == "title-pill" })
        XCTAssertEqual(group.tap, row.id, "the pill presses the authored row")

        waitFor("the pill's title view") { route.navigationItem.titleView is HeaderTitleView }
        let view = try XCTUnwrap(route.navigationItem.titleView as? HeaderTitleView)
        waitFor("the pill's title lays out") { view.bounds.height > 0 && view.avatar.bounds.width > 0 }
        window?.layoutIfNeeded()
        view.layoutIfNeeded()
        XCTAssertEqual(view.title.text, "Studio", "the title is the heading's words alone")
        XCTAssertFalse(view.avatar.isHidden)
        XCTAssertEqual(view.avatar.bounds.width, 32, accuracy: 0.5)
        XCTAssertEqual(view.intrinsicContentSize.height, 44, "the bar's title height")
        XCTAssertGreaterThanOrEqual(view.intrinsicContentSize.width, 32 + 8 + 20, "the mark, the gap and the padding")
        let capsule = try XCTUnwrap(descendants(of: view).compactMap { $0 as? UIVisualEffectView }.first,
                                    "the glass capsule behind the mark and the words")
        XCTAssertFalse(capsule.isHidden)
        XCTAssertEqual(capsule.bounds.height, view.bounds.height, accuracy: 0.5, "the capsule fills the title")
        if #available(iOS 26.0, *) {
            let glass = try XCTUnwrap(capsule.effect as? UIGlassEffect, "the platform's glass on iOS 26")
            XCTAssertTrue(glass.isInteractive, "the pill presses its row")
            XCTAssertNil(glass.tintColor, "no authored glass tint")
        } else {
            XCTAssertEqual(capsule.layer.cornerRadius, 22, accuracy: 0.5, "the authored radius")
        }
        // The authored padding is physical: `padding="0 14px 0 6px"` is 6 on
        // the left and 14 on the right, whatever the direction.
        let stack = try XCTUnwrap(view.avatar.superview as? UIStackView, "the mark's stack")
        let laid = stack.convert(stack.bounds, to: view)
        let capsuleFrame = capsule.convert(capsule.bounds, to: view)
        XCTAssertEqual(laid.minX - capsuleFrame.minX, 6, accuracy: 0.5, "padding-left")
        XCTAssertEqual(capsuleFrame.maxX - laid.maxX, 14, accuracy: 0.5, "padding-right")
        XCTAssertEqual(view.accessibilityLabel, "Studio")
        XCTAssertTrue(view.isEnabled, "the pill presses its row")
        XCTAssertEqual(taps(session), 0, "no tap yet")
        view.sendActions(for: .touchUpInside)
        waitFor("the title's tap reaches its row") { taps(session) == 1 }
        XCTAssertTrue(try XCTUnwrap(p.views.values.first { $0.props["testId"] == "header-home" }).isHidden,
                      "the authored header is still the bar's")
    }

    /// A row around the heading with no material is no pill: the title keeps
    /// the bar's drawing, and a symbol before the heading stays a glyph of its
    /// line, as it was.
    func testARowWithNoMaterialIsNoPill() throws {
        let session = ExactApp.shared.makeSession(label: "plain-title-\(UUID().uuidString)")
        defer { session.destroy() }
        let p = session.presenter
        let header = NodeView(id: 1, kind: "view", presenter: p)
        let row = NodeView(id: 2, kind: "view", presenter: p)
        let heading = NodeView(id: 3, kind: "text", presenter: p)
        let mark = NodeView(id: 4, kind: "image", presenter: p)
        row.applyStyle(["display": "flex", "flex_direction": "row"])
        heading.props = ["text": "Studio", "accessibilityRole": "heading"]
        mark.props = ["imageSource": "symbol:checkmark.seal.fill", "symbolName": "checkmark.seal.fill"]
        mark.applyStyle(["width": 32, "height": 32])
        header.addSubview(row); row.addSubview(mark); row.addSubview(heading)
        let group = try XCTUnwrap(HeaderTitle(header: header, heading: heading, tap: nil, apart: []))
        XCTAssertNil(group.pill)
        XCTAssertNil(group.avatar)
        XCTAssertEqual(group.titleGlyphs.map(\.name), ["checkmark.seal.fill"])
    }

    /// A mark keeps both authored points: a symbol wider than it is tall is
    /// drawn at 40 by 20, not squashed to their smaller side.
    func testANonSquareMarkKeepsItsAuthoredWidthAndHeight() throws {
        let session = ExactApp.shared.makeSession(label: "mark-size-\(UUID().uuidString)")
        defer { session.destroy() }
        let p = session.presenter
        let header = NodeView(id: 1, kind: "view", presenter: p)
        let row = NodeView(id: 2, kind: "view", presenter: p)
        let heading = NodeView(id: 3, kind: "text", presenter: p)
        let mark = NodeView(id: 4, kind: "image", presenter: p)
        row.props = ["backgroundMaterial": "glass"]
        row.applyStyle(["display": "flex", "flex_direction": "row"])
        heading.props = ["text": "Studio", "accessibilityRole": "heading"]
        mark.props = ["imageSource": "symbol:wordmark", "symbolName": "wordmark", "faceBoxSize": "40x20"]
        // A glass row holds its children in its material's content view, as the
        // presenter puts them there.
        header.addSubview(row)
        row.container.addSubview(mark)
        row.container.addSubview(heading)
        let group = try XCTUnwrap(HeaderTitle(header: header, heading: heading, tap: nil, apart: []))
        XCTAssertNotNil(group.pill)
        XCTAssertEqual(try XCTUnwrap(group.avatar, "the sized symbol at the pill's head").size,
                       CGSize(width: 40, height: 20))
    }

    /// The fixture booted in a window of a phone's size, its first route shown.
    private func boot(scene: UIWindowScene) throws -> ExactSession {
        let session = ExactApp.shared.makeSession(label: "title-glass-pill-\(UUID().uuidString)")
        self.session = session
        let view = ExactView(session: session), host = UIViewController()
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.addSubview(view)
        self.window = window
        XCTAssertNil(session.boot(plan: try fixturePlan("TITLE_GLASS_PILL"), size: window.bounds.size).error)
        view.frame = host.view.bounds
        view.layoutIfNeeded()
        waitFor("the first route") { session.presenter.navigationHost.primaryNavigation?.topViewController is RouteController }
        return session
    }

    /// The authored `taps` slot the title's press counts.
    private func taps(_ session: ExactSession) -> Int {
        let text = session.agent(#"{"op":"state"}"#)
        guard let json = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else { return 0 }
        return (json["slots"] as? [String: Any])?["taps"] as? Int ?? json["taps"] as? Int ?? 0
    }

    private func descendants(of view: UIView) -> [UIView] {
        view.subviews + view.subviews.flatMap { descendants(of: $0) }
    }
}
#endif
