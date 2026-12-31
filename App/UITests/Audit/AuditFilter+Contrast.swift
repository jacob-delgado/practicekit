import XCTest

/// The rules by which the audit's filter judges contrast in the window's
/// picture (``WindowPicture``): a text the audit misjudges; what the
/// app draws on a material of the system's, in the sidebar among them;
/// and the label the system draws on the sidebar's selection.
/// `ContrastInPictureUITests`, `GroundInPictureUITests`,
/// `SidebarContrastUITests` and `SelectionLabelUITests` hold them to
/// pictures drawn pixel by pixel.
///
/// Each fails closed: an issue is left out only where the picture shows
/// what is drawn reads well. Where it shows nothing drawn, can't tell
/// the marks apart, or can't measure one, the issue is kept, and the
/// audit's verdict stands.
extension XCUIApplication.AuditFilter {
    /// The contrast WCAG asks of body text, asked of every text the
    /// audit misjudges, and of the app's own on a material.
    static let readable = 4.5

    /// The contrast WCAG asks of a graphic that conveys something, an
    /// icon or a symbol (1.4.11), asked of the app's own on a material.
    static let visible = 3.0

    /// Whether the audit misjudges a text framed `frame`: whether
    /// `picture`, the window's, draws it at 4.5:1 or more. No for one
    /// the picture shows nothing of, or can't measure: the audit's
    /// verdict stands.
    ///
    /// The audit fails a text that reads well by what its glyphs draw,
    /// wherever its frame stands. Off a whole point down the screen:
    /// the Journal calendar's caption in some forty placings
    /// (2026-12-26), and a step's countdown, at body size, its glyphs
    /// #DFDFDF on #2B2C2E, 10.5:1, failing at 332.5 and 333.5 and
    /// passing at 333.0 (2026-12-27). And on a whole point, by its
    /// glyphs alone: the session's clock, #272727 on white, 14.9:1, in
    /// one frame, failed every one of six audits showing 0:14, and
    /// passed every one showing 0:03, 0:05 or 0:15; moved half a point
    /// across, 0:14 still failed (2026-12-30). So no frame tells where
    /// it errs, and every text it fails is measured.
    ///
    /// A text of the app's own on a material of the system's (a
    /// popover's window, the inspector) is judged so too, the picture
    /// reading the material's dither as its ground; one past the
    /// window's frame never comes here: it is left out as any such text
    /// is.
    static func isMisjudgedText(framed frame: CGRect, in picture: WindowPicture) -> Bool {
        guard let contrast = picture.contrast(of: frame) else { return false }
        return contrast >= readable
    }

    /// Whether a text framed `frame`, in the sidebar, is left out of
    /// the audit: when `picture` draws words, and every mark in it at 4.5:1
    /// or more, the words, a count or a faint start among them, a short
    /// first word of `label` too, but for the icon it leads with, which a
    /// row's text holds in its frame with no frame of its own, held to the
    /// 3:1 WCAG asks of a graphic (``visible``), as is what is drawn on
    /// the icon, against it, as a cover's note; on a first mark that
    /// isn't the icon, it is held to 4.5:1 against that mark
    /// (``WindowPicture/iconAndWords(in:label:)``). The audit failed the
    /// sidebar's own rows there as they read well, white at 14.9:1 beside
    /// their icons at 4.6:1 in Dark Mode, "Play", "Setlists" and "Theory
    /// and Cards" in turn (2026-12-30). Kept where a mark is fainter,
    /// the frame draws no words, or more than three marks, a cover:
    /// nothing shows it reads well.
    static func isLeftOutInSidebar(
        framed frame: CGRect, labeled label: LabelWidths, in picture: WindowPicture
    ) -> Bool {
        guard let drawn = picture.iconAndWords(in: frame, label: label), !drawn.words.isEmpty
        else { return false }
        return (drawn.icon ?? visible) >= visible && drawn.onIcon.allSatisfy { $0 >= visible }
            && drawn.words.allSatisfy { $0 >= readable }
    }

    /// Whether a graphic framed `frame` in the sidebar, an image or a
    /// symbol, is left out of the audit: when `picture` draws every
    /// mark in it at 3:1 or more (``visible``). Kept where it draws
    /// nothing, or can't be measured.
    static func isGraphicLeftOutInSidebar(
        framed frame: CGRect, in picture: WindowPicture
    ) -> Bool {
        guard let contrast = picture.contrast(ofFaintestIn: frame) else { return false }
        return contrast >= visible
    }

    /// White, the color AppKit draws a selected row's label in on the
    /// selection's highlight (`alternateSelectedControlTextColor`).
    static let selectedLabel: UInt32 = 0xFFFFFF

    /// Whether the text framed `frame`, in the selected row of the
    /// sidebar framed `sidebar`, is the label the system draws there:
    /// when `picture` draws every mark in it white, on a ground other
    /// than the one most of the sidebar shows, its selection's
    /// highlight. A text the app colors there, darker or fainter, or
    /// one on the sidebar's own ground, is not. Whatever the highlight's
    /// contrast: it is the person's accent, which the system draws, white
    /// on yellow at 1.6:1 and on graphite at 2.9:1 in Light Mode, as it
    /// draws them for every app, and the HIG asks an app to use the
    /// system's selection, not to change it.
    static func isSelectionLabel(
        framed frame: CGRect, in picture: WindowPicture, sidebar: CGRect
    ) -> Bool {
        picture.drawsOnly(
            selectedLabel, framed: frame, offTheGroundOf: sidebar, edges: selectionLabelEdges)
    }

    /// How the selection label's rule reads a frame's edges: as the Mac
    /// blends text, as the system's label on the yellow selection draws
    /// them up to eight levels off the straight line every other rule
    /// reads them on (``WindowPicture/EdgeBlend/text``).
    static let selectionLabelEdges = WindowPicture.EdgeBlend.text

    /// What `picture` draws in `frame` as the selection label's rule
    /// reads it, for a failure's report: the marks it judged, not the
    /// label's own edges, which read straight make a second mark.
    static func selectionLabelReading(framed frame: CGRect, in picture: WindowPicture) -> String {
        picture.reading(of: frame, edges: selectionLabelEdges)
    }

    /// Whether a control of the app's own framed `frame`, on a
    /// material of the system's, is left out of the audit: when `picture`
    /// measures it at 4.5:1 or more, its label being text, as a
    /// borderless button's measures. Kept where it can't measure it, a
    /// bezel or a track and its knob around the label: nothing shows the
    /// label reads well.
    static func isControlLeftOutOnMaterial(
        framed frame: CGRect, in picture: WindowPicture
    ) -> Bool {
        guard let contrast = picture.contrast(of: frame) else { return false }
        return contrast >= readable
    }

    /// Whether a graphic of the app's own framed `frame`, an image or
    /// a symbol, on a material of the system's, is left out of the
    /// audit: when `picture` measures it at 3:1 or more, the contrast
    /// WCAG asks of a graphic (``visible``). Kept where it can't measure
    /// it.
    static func isGraphicLeftOutOnMaterial(
        framed frame: CGRect, in picture: WindowPicture
    ) -> Bool {
        guard let contrast = picture.contrast(of: frame) else { return false }
        return contrast >= visible
    }
}
