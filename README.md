# Scrolla

Capture a long PDF as you scroll, or turn a slide presentation into a PDF as you flip through it. Scrolla stitches overlapping frames, skips repeated slides and lets you review the result before saving.

[Download v0.2.1](https://github.com/rick20020427-design/Scrolla/releases/tag/v0.2.1) · [简体中文](README.zh-CN.md) · [MIT license](LICENSE)

**macOS 14+** · Apple silicon download · Simplified Chinese interface · On-device processing

![Scrolla home screen with scrolling, slide and region capture controls](docs/home.png)

## Why I built it

During an internship, I had permission to save selected excerpts from long records and presentations. The work involved taking overlapping screenshots, finding where one ended and the next began, and sorting out duplicate slides after a presenter went back a page. I built Scrolla to handle those repetitive steps while leaving the choice of what to capture and keep in my hands. The practice document uses fictional data.

## First capture

1. Unzip the download and move `Scrolla.app` to Applications. This build is ad hoc signed and hasn't been notarized by Apple. Gatekeeper may block it. You can also [build from source](#build-and-test).
2. Open Scrolla and click **打开练习文档** to open the local practice page in your browser. Choose a capture mode. Allow Screen Recording when macOS prompts you, then relaunch if requested. Updates may require reauthorization.
3. Select the browser window, then drag around the content in its preview. Keep the window size and zoom fixed. Leave out sticky headers, scrollbars and controls. Press Esc or right-click to cancel.
4. Scroll or advance slides, then click **完成** to review. Choose **导出 PDF** to save a paginated PDF or press ⌘S for a single vertical PNG.

| Mode | Global | On the home screen |
| --- | --- | --- |
| 滚动长截图 · Scrolling capture | ⌃⇧1 | ⌘1 |
| 幻灯片采集 · Slide capture | ⌃⇧2 | ⌘2 |
| 区域截图 · One region | ⌃⇧3 | ⌘3 |

Closing the window leaves Scrolla in the menu bar. Click the viewfinder icon or hover over the blue tab at the top of the main display. The menu lets you disable the tab and global shortcuts independently. Quit with ⌘Q.

## Scrolling and slides

**Scrolling.** Wait for the first pixel count. Scroll down with about a third of the previous view still visible. You can pause, change speed or scroll back. The image grows only when you pass the furthest point already saved.

| Capture bar | What to do |
| --- | --- |
| 未接上 | Click the thumbnail to see the last saved view. Scroll back until the two views overlap, then continue downward. |
| 已定位 | Scroll down by the displayed distance to reach the previous endpoint. |
| 已接上 | The views match again. Keep scrolling. |

Scrolla leaves unmatched frames out. Check the seams before exporting. Large jumps, blank areas, repeated rows, sideways movement and animations can make matches unreliable. Fixed headers and footers are not removed automatically.

**Slides.** Advance slides yourself and wait for the count to change. Choose a settling time of 0.16, 0.32 or 0.8 seconds. Scrolla skips identical frames and keeps small changes, such as a single digit. Orange outlines flag changes for review and stay out of the export. Use **补拍** to keep a frame manually. Rapid transitions and animation can cause missed or extra pages. You can reorder, remove and restore slides before exporting one per PDF page.

## Review and privacy

- Add arrows, boxes, highlights or text. Use **遮挡** for solid black redaction. Applying edits replaces the covered pixels and cannot be undone. Highlighting leaves the original content visible.
- **提取文字** runs Chinese and English OCR on device. Check numbers and column order. Press ⌘C to copy an image. In slide mode, edits, OCR and copying apply to the selected slide.
- Capture only material you have permission to save. Window locking is on by default. Turning it off can include other windows covering the selected area.
- Scrolla has no network service or persistent capture history. Closing the window keeps the session in memory until you clear it or quit. Clipboard managers, Universal Clipboard and synced export folders may retain copies.
- Sessions stop at about 440 MiB of committed images or 800 fragments. PNG export and image copying support up to 90 million pixels and 65,000 pixels in height. Use PDF for larger captures.

## Build and test

Install Xcode Command Line Tools with the macOS 14 SDK or newer. Scrolla uses SwiftUI, AppKit, ScreenCaptureKit and Vision with no third-party dependencies.

```sh
bash build.sh
bash test.sh
```

The build produces `build/Scrolla.app`. Tests generate synthetic samples in `build/samples` and cover PNG and PDF round trips, slide changes and duplicates, uneven scrolling, recovery after a gap, horizontal jitter, noise and small increments. They run without screen recording permission.

The menu bar and Dock icons share [CaptureMark.swift](Sources/CaptureMark.swift). After changing the artwork, run `bash Tools/icons.sh` before rebuilding.
