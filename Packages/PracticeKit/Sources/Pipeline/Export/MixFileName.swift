import Foundation

/// The name of an exported mix's file: `<title> - <label> - 120 BPM.m4a`,
/// made safe for any title a song can have.
public enum MixFileName {
    /// The file name of the mix `label` of the song `title`, at `bpm`
    /// when its tempo is known. A "/" or ":" in the title becomes "-",
    /// and dots leading it go, so the name is one file's and never hidden;
    /// a title too long for a file's name is shortened, keeping the
    /// variant and tempo whole, which tell a mix from the song's others.
    public static func name(
        title: String, label: String, bpm: Int?, fileExtension: String
    )
        -> String
    {
        let tempo = bpm.map { " - \($0) BPM" } ?? ""
        let ending = " - \(label)\(tempo).\(fileExtension)"
        let title = ItemName.safe(title, maximumBytes: ItemName.maximumBytes - ending.utf8.count)
        return (title ?? "") + ending
    }
}
