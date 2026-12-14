import SwiftUI

/// The sheet Today shows: one at a time, so a second asked for while one
/// is open, from the Session menu, can't be dropped or left to open on
/// its own once the first closes. ``TodayModel/open(_:)`` refuses it, and
/// the menu's items wait while one shows, so they never look able to.
enum TodaySheet: Equatable {
    /// Edit Plan.
    case editPlan
    /// The song to work on.
    case pickSong
    /// Choose Scale, from its button or the Session menu.
    case chooseScale
    /// The two-chord chooser: asked for, or chord changes turned on with
    /// no song to take them from.
    case chooseChords
}

extension TodayModel {
    /// Whether `shown` is Today's sheet, for its `.sheet(isPresented:)`;
    /// closed, Today shows none.
    func showing(_ shown: TodaySheet) -> Binding<Bool> {
        Binding(
            get: { self.sheet == shown },
            set: { isShown in
                if !isShown { self.close(shown) }
            })
    }
}
