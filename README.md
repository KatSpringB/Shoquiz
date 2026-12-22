# Shoquiz

A quiz app for studying and teaching. Make your own quizzes, take them, and
share them with people nearby.

[Website](https://shoquiz.vercel.app) · [Support](https://shoquiz.vercel.app/support.html)

## Features

- **Quiz maker** with typed, two-choice, explanation, fill-in-the-blank and
  HTML questions
- **Library** with tags, backgrounds and multiple app icons
- **Teach ME** Apple Intelligence teaches you (iOS 26 or later with Apple Intelligence)
- **Planner** Study Reminders 
- **Apple Watch app** Study on the go
- **Languages:** English, Spanish, French, Hebrew and Japanese

## Shoquiz+

Ever since I got terminated from the App Store, I have Been Publishing builds elsewhere. Non App Store Builds are DRM Free.

## Building

1. Clone this repository.
2. Open `Shoquiz NiOS/Shoquiz NiOS.xcodeproj` in Xcode.
3. Let Swift Package Manager download ZIPFoundation.
4. In **Signing & Capabilities**, choose your own team and bundle identifiers
   for each target.
5. Select the **Shoquiz** scheme and run.

## Quiz files

Quizzes are saved as `.shoquizn` files, a JSON format containing a title and
the questions.

## Repository layout

| Path | Contents |
| --- | --- |
| `Shoquiz NiOS/` | The Shoquiz iOS app |
| Everything else | Other and older projects, tools and assets |

## License

Shoquiz NiOS uses the [Shoquiz KO (Kinda-Open) License](Shoquiz%20NiOS/LICENCE).
Distributing it on the App Store or through notarized alternative distribution
needs written permission.

Other projects in this repository are covered by the [root license](LICENSE),
except folders with their own license file and third-party files.

## Contact

[Open an issue](https://github.com/KatSpringB/squiz/issues) or email
katspringb@icloud.com.