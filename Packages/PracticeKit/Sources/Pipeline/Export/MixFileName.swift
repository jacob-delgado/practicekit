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

    /// Whether the mix's file `name` was made for the song `title`: its
    /// title made safe for a file, as ``name(title:label:bpm:fileExtension:)``
    /// makes it, beside the same ending.
    public static func name(_ name: String, isMadeFor title: String) -> Bool {
        guard let named = songTitle(ofFileName: name) else { return false }
        let ending = name.utf8.count - named.utf8.count
        return ItemName.safe(title, maximumBytes: ItemName.maximumBytes - ending) == named
    }

    /// The title of the song a mix's file `name` was made for, as
    /// ``name(title:label:bpm:fileExtension:)`` made it safe: what comes
    /// before its label. Nil for a name no mix has.
    public static func songTitle(ofFileName name: String) -> String? {
        guard let dot = name.lastIndex(of: ".") else { return nil }
        var named = name[..<dot]
        if let tempo = named.wholeMatch(of: /(.*) - [0-9]+ BPM/) { named = tempo.1 }
        return ExportVariant.title(in: named, beforeLabelOpenedBy: " - ", closedBy: "")
    }
}
