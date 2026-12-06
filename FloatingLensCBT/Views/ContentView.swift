import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject var settings: AppSettings

    @StateObject private var cbtController = CBTWebViewController()
    @StateObject private var lensController = LensWebViewController()

    // Floating bubble position & visibility
    @State private var bubblePosition: CGPoint = CGPoint(x: 44, y: 220)
    @State private var bubbleInitialized = false
    @State private var isBubbleHidden = false
    @State private var showQuickMenu = false
    @State private var showSettings = false

    // Snip & Lens states
    @State private var capturedSnapshot: UIImage? = nil
    @State private var lastCroppedImage: UIImage? = nil
    @State private var showResultWindow = false
    @State private var isUploadingLens = false
    @State private var lensResult: LensLoadResult? = nil
    @State private var lensError: String? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 1. Main fullscreen CBT WebView
                CBTWebView(
                    controller: cbtController,
                    startURL: settings.startURL,
                    userAgent: settings.userAgent,
                    antiBlurEnabled: settings.antiBlurEnabled
                )
                .ignoresSafeArea(edges: .bottom)

                // Subtle loading indicator at very top
                if cbtController.isLoading {
                    VStack {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .tint(.blue)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }

                // 2. Invisible triple-tap top-right zone to restore hidden bubble
                if isBubbleHidden {
                    VStack {
                        HStack {
                            Spacer()
                            Color.clear
                                .frame(width: 72, height: 72)
                                .contentShape(Rectangle())
                                .onTapGesture(count: 3) {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                        isBubbleHidden = false
                                    }
                                }
                        }
                        Spacer()
                    }
                }

                // 3. Floating Lens Bubble
                if !isBubbleHidden && capturedSnapshot == nil {
                    floatingBubble(in: geo.size)
                }

                // 4. Floating Google Lens Result Window
                if showResultWindow && capturedSnapshot == nil {
                    FloatingResultWindow(
                        webController: lensController,
                        result: lensResult,
                        isUploading: isUploadingLens,
                        errorMessage: lensError,
                        onRetry: {
                            if let img = lastCroppedImage {
                                runLensUpload(image: img, viewport: geo.size)
                            }
                        },
                        onResnip: {
                            showResultWindow = false
                            startSnip()
                        },
                        onClose: {
                            showResultWindow = false
                        }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
                }

                // 5. Fullscreen Snip / Crop Overlay
                if let snapshot = capturedSnapshot {
                    SnipOverlayView(
                        snapshot: snapshot,
                        onCancel: {
                            capturedSnapshot = nil
                        },
                        onConfirm: { cropped in
                            capturedSnapshot = nil
                            lastCroppedImage = cropped
                            runLensUpload(image: cropped, viewport: geo.size)
                        }
                    )
                    .transition(.opacity)
                    .zIndex(50)
                }
            }
            .onAppear {
                if !bubbleInitialized {
                    bubblePosition = CGPoint(x: geo.size.width - 36, y: geo.size.height * 0.45)
                    bubbleInitialized = true
                }
            }
        }
        .confirmationDialog("Menu CBT", isPresented: $showQuickMenu, titleVisibility: .visible) {
            Button("Scan Soal (Lens)") {
                startSnip()
            }
            Button("Reload Halaman CBT") {
                cbtController.reload()
            }
            Button("Kembali (Back)") {
                cbtController.goBack()
            }
            Button("Buka Hasil Lens Terakhir") {
                if lensResult != nil {
                    showResultWindow = true
                }
            }
            .disabled(lensResult == nil)
            Button("Pengaturan URL & User-Agent") {
                showSettings = true
            }
            Button("Sembunyikan Bubble (3x Tap Kanan Atas)") {
                isBubbleHidden = true
            }
            Button("Batal", role: .cancel) {}
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheetView {
                cbtController.load(urlString: settings.startURL, userAgent: settings.userAgent)
            }
            .environmentObject(settings)
        }
    }

    private func floatingBubble(in containerSize: CGSize) -> some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.82))
                .frame(width: 50, height: 50)
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.35), lineWidth: 1.5)
                )
                .shadow(color: Color.black.opacity(0.3), radius: 6, x: 0, y: 3)

            Image(systemName: "viewfinder")
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(.white)
        }
        .opacity(settings.bubbleOpacity)
        .position(bubblePosition)
        .onTapGesture {
            startSnip()
        }
        .onLongPressGesture(minimumDuration: 0.4) {
            let impact = UIImpactFeedbackGenerator(style: .medium)
            impact.impactOccurred()
            showQuickMenu = true
        }
        .gesture(
            DragGesture()
                .onChanged { value in
                    let clampedX = max(28, min(value.location.x, containerSize.width - 28))
                    let clampedY = max(56, min(value.location.y, containerSize.height - 56))
                    bubblePosition = CGPoint(x: clampedX, y: clampedY)
                }
                .onEnded { value in
                    let snapLeft = value.location.x < containerSize.width / 2
                    let targetX: CGFloat = snapLeft ? 32 : containerSize.width - 32
                    let clampedY = max(56, min(value.location.y, containerSize.height - 56))
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                        bubblePosition = CGPoint(x: targetX, y: clampedY)
                    }
                }
        )
    }

    private func startSnip() {
        cbtController.takeSnapshot { image in
            if let image = image {
                withAnimation(.easeInOut(duration: 0.15)) {
                    capturedSnapshot = image
                }
            }
        }
    }

    private func runLensUpload(image: UIImage, viewport: CGSize) {
        showResultWindow = true
        isUploadingLens = true
        lensError = nil

        let vpw = max(320, Int(viewport.width))
        let vph = max(480, Int(viewport.height))

        Task {
            do {
                let res = try await LensUploader.shared.uploadToGoogleLens(
                    image: image,
                    viewportWidth: vpw,
                    viewportHeight: vph
                )
                await MainActor.run {
                    self.lensResult = res
                    self.isUploadingLens = false
                    self.lensError = nil
                }
            } catch {
                await MainActor.run {
                    self.isUploadingLens = false
                    self.lensError = error.localizedDescription
                }
            }
        }
    }
}
