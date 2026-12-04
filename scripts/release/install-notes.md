## Installing

1. Download `PracticeKit-<version>.dmg` below, open it, and drag PracticeKit
   to your Applications folder.
2. PracticeKit isn't signed with an Apple Developer ID yet, so the first
   time you open it macOS will refuse. Allow it once, either way:
   - **System Settings:** open PracticeKit and choose **Done** in the
     warning. Then open **System Settings → Privacy & Security**, scroll to
     **Security**, click **Open Anyway** beside "PracticeKit was blocked",
     and confirm with your password.
   - **Terminal:** run the line below, then open PracticeKit as usual.

     ```sh
     xattr -dr com.apple.quarantine /Applications/PracticeKit.app
     ```

You only do this once. After that, new versions install through
**PracticeKit → Check for Updates…**.
