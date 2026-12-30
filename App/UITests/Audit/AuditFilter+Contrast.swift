import XCTest

/// The rules by which the audit's filter judges contrast in the window's
/// picture (``WindowPicture``): a text the audit misjudges, off a whole
/// point; what the app draws on a material of the system's, in the
/// sidebar among them; and the label the system draws on the sidebar's
/// selection. `ContrastInPictureUITests` and `SidebarContrastUITests`
/// hold them to pictures drawn pixel by pixel.
extension XCUIApplication.AuditFilter {
    /// The contrast WCAG asks of body text, asked of every text the
    /// audit misjudges, and of the app's own on a material.
    static let readable = 4.5

    /// The contrast WCAG asks of a graphic that conveys something, an
    /// icon or a symbol (1.4.11), asked of the app's own on a material.
    static let visible = 3.0

    /// Whether the audit misjudges a text framed `frame`: its top off a
    /// whole point down the screen.
    ///
    /// The audit fails such a text, and passes it on a whole point,
    /// though its pixels are the same: the Journal calendar's caption
    /// in some forty placings (2026-12-26), and a step's countdown, at
    /// body size, in eighteen audits (2026-12-27): at 332.5 and 333.5
    /// it failed every time, at 333.0 it passed every time, its glyphs
    /// #DFDFDF on #2B2C2E, 10.5:1, a pixel lower each time. Where its
    /// frame stood across the screen made no difference.
    static func misjudges(_ frame: CGRect) -> Bool {
        frame.minY != frame.minY.rounded()
    }

    /// Whether a text framed `frame` is one the audit misjudges that
    /// `picture`, the window's, draws at 4.5:1 or more. No for a text
    /// on a whole point, or one the picture can't measure: the audit's
    /// verdict stands. The picture is measured only for a misjudged
    /// text.
    static func isMisjudgedText(framed frame: CGRect, in picture: WindowPicture) -> Bool {
        misjudges(frame) && drawsReadably(framed: frame, in: picture)
    }

    /// Whether a text of the app's own framed `frame`, on a material of
    /// the system's (a popover's window, the inspector), is left out of
    /// the audit: when `picture`, the window's, draws it at 4.5:1 or
    /// more. No when the picture can't tell it from what's beside it
    /// (an icon, a cover): nothing shows it reads well. One past the
    /// window's frame never comes here: it is left out as any such
    /// text is.
    static func isLeftOutOnMaterial(framed frame: CGRect, in picture: WindowPicture) -> Bool {
        drawsReadably(framed: frame, in: picture)
    }

    /// Whether a text framed `frame`, in the sidebar, is left out of
    /// the audit: when `picture` draws the icon it leads with, which a
    /// row's text holds in its frame with no frame of its own, at 3:1 or
    /// more, the contrast WCAG asks of a graphic (``visible``), and every
    /// other mark in it at 4.5:1 or more, the words, a count or a faint
    /// start among them, a short first word of `label` too
    /// (``WindowPicture/iconAndWords(in:label:)``). The audit
    /// failed the sidebar's own rows there as they read well, white at
    /// 14.9:1 beside their icons at 4.6:1 in Dark Mode, "Play",
    /// "Setlists" and "Theory and Cards" in turn (2026-12-30). Kept where
    /// a mark is fainter, or the frame draws more than three, a cover:
    /// nothing shows it reads well.
    static func isLeftOutInSidebar(
        framed frame: CGRect, labeled label: LabelWidths, in picture: WindowPicture
    ) -> Bool {
        guard let drawn = picture.iconAndWords(in: frame, label: label) else { return false }
        return (drawn.icon ?? visible) >= visible && drawn.words.allSatisfy { $0 >= readable }
    }

    /// Whether a graphic framed `frame` in the sidebar, an image or a
    /// symbol, is left out of the audit: when `picture` draws every
    /// mark in it at 3:1 or more (``visible``). Kept where it can't be
    /// measured, as nothing is drawn around a graphic there.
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
    /// one on the sidebar's own ground, is not.
    static func isSelectionLabel(
        framed frame: CGRect, in picture: WindowPicture, sidebar: CGRect
    ) -> Bool {
        picture.drawsOnly(selectedLabel, framed: frame, offTheGroundOf: sidebar)
    }

    /// Whether a control of the app's own framed `frame`, on a
    /// material of the system's, is left out of the audit: unless
    /// `picture` measures it under 4.5:1, as a borderless button's
    /// faint label measures, its label being text. One it can't
    /// measure, a bezel or a track and its knob around the label, is
    /// left to its preview's renders.
    static func isControlLeftOutOnMaterial(
        framed frame: CGRect, in picture: WindowPicture
    ) -> Bool {
        guard let contrast = picture.contrast(of: frame) else { return true }
        return contrast >= readable
    }

    /// Whether a graphic of the app's own framed `frame`, an image or
    /// a symbol, on a material of the system's, is left out of the
    /// audit: unless `picture` measures it under 3:1, the contrast WCAG
    /// asks of a graphic (``visible``). One it can't measure is left
    /// to its preview's renders.
    static func isGraphicLeftOutOnMaterial(
        framed frame: CGRect, in picture: WindowPicture
    ) -> Bool {
        guard let contrast = picture.contrast(of: frame) else { return true }
        return contrast >= visible
    }

    /// Whether `picture` draws the text framed `frame` at 4.5:1 or
    /// more; no when it can't measure it.
    private static func drawsReadably(framed frame: CGRect, in picture: WindowPicture) -> Bool {
        guard let contrast = picture.contrast(of: frame) else { return false }
        return contrast >= readable
    }
}
