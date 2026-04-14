# Close Call

<img src="logo.png" alt="Close Call" width="15%">

Video calling over peer-to-peer Wi-Fi. No internet required. Like a walkie-talkie, but for video calls.

## About

Close Call is an iOS video calling app built on Apple's [Wi-Fi Aware](https://developer.apple.com/documentation/wifiaware) framework (iOS 26). Calls are made directly between devices over peer-to-peer Wi-Fi (NAN), no internet connection, router, or cell service needed.

## Features

- Video and audio calling
- Peer-to-peer over Wi-Fi Aware (NAN)
- End-to-end encrypted (ECDH + AES-256-GCM)
- CallKit integration (native incoming call UI, lock screen support for audio calls)
- Call history
- Picture-in-Picture
- Device pairing via DeviceDiscoveryUI
- iPad and iPhone support

## Technical Details

### Streaming Pipeline

The pipeline is custom-built using only native frameworks with no third-party dependencies.

```
Camera/Mic → Encode → RTP Packetize → Encrypt → Wi-Fi Aware → Decrypt → Depacketize → Decode → Render
```

| Stage | Implementation |
|-------|---------------|
| Video encoding/decoding | H.264 via VideoToolbox |
| Audio encoding/decoding | AAC via AudioToolbox |
| Packetization | RTP with FU-A fragmentation for large NAL units |
| Encryption | ECDH key exchange (P-256), AES-256-GCM via CryptoKit |
| Transport | UDP over Wi-Fi Aware |
| Rendering | AVKit with media synchronization |

### Architecture

| Layer | Responsibility |
|-------|---------------|
| `CallCoordinator` | CallKit, call lifecycle, incoming connections |
| `StreamingService` | Capture → encode → send, receive → decode → render |
| `ConnectionService` | RTP, encryption, heartbeat, UDP transport |
| `HandshakeService` | Connection establishment, key exchange |
| `MediaEncoder` / `MediaDecoder` | H.264 + AAC |
| `MediaCapture` | Camera and microphone via AVFoundation |

### Built With

- Swift
- SwiftUI / UIKit
- Wi-Fi Aware (NAN)
- AVFoundation
- VideoToolbox
- AudioToolbox
- CallKit
- Core Data
- CryptoKit

## Requirements

- iOS 26+
- Two devices with Wi-Fi Aware support
- Xcode 26+

> **Note:** Both devices must have the app open to make a call. There is no peer-to-peer solution for push notifications on iOS (APNs requires network), so coordinate with the other person before calling.

## Installation

1. Clone the repo
   ```sh
   git clone https://github.com/salnav/close-call.git
   ```
2. Open in Xcode
   ```sh
   open "Close Call.xcodeproj"
   ```
3. Build and run on two physical devices

## Contributing

Any contributions you make are greatly appreciated. If you have a suggestion that would make this better, please fork the repo and create a pull request. You can also open an issue for enhancement requests or bugs. Thanks!

## Contact

If you have any questions or want to chat about the project my email is sal.navroz@gmail.com :)
