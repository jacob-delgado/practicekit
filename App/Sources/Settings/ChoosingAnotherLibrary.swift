import SwiftUI

extension View {
    /// Presents, while `isPresented`, the panel that chooses another
    /// library, as Settings › Storage's Choose… and the window reading a
    /// slow library's Choose Another Library… open it alike: folders
    /// only, saying what to choose, its button named for what it does.
    /// The folder chosen opens once leaving this library allows
    /// (`StorageModel.choose`); a panel that gives no folder says so in
    /// the banner.
    func choosingAnotherLibrary(isPresented: Binding<Bool>) -> some View {
        fileImporter(isPresented: isPresented, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let folder): Task { await StorageModel.choose(folder) }
            case .failure: StorageModel.sayFolderNotGiven()
            }
        }
        .fileDialogMessage(Text("Choose the folder that holds your PracticeKit library."))
        .fileDialogConfirmationLabel(Text("Choose Library"))
    }
}
