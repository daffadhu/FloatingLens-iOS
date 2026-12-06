import SwiftUI
import UIKit

struct FloatingResultWindow: View {
    @ObservedObject var webController: LensWebViewController
    let result: LensLoadResult?
    let isUploading: Bool
    let errorMessage: String?
    let onRetry: () -> Void
    let onResnip: () -> Void
    let onClose: () -> Void

    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var isExpanded: Bool = false

    var body: some View {
        GeometryReader { geo in
            let cardWidth = isExpanded ? geo.size.width - 16 : min(geo.size.width - 24, 380)
            let cardHeight = isExpanded ? geo.size.height * 0.80 : min(geo.size.height * 0.56, 480)

            VStack(spacing: 0) {
                // Header bar (draggable)
                HStack(spacing: 12) {
                    Image(systemName: "line.3.horizontal")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.secondary)

                    Text("Google Lens")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.primary)

                    if isUploading || webController.isLoading {
                        ProgressView()
                            .scaleEffect(0.75)
                    }

                    Spacer()

                    Button {
                        webController.goBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(webController.canGoBack ? .primary : .secondary.opacity(0.4))
                    }
                    .disabled(!webController.canGoBack)

                    Button {
                        webController.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.primary)
                    }

                    Button(action: onResnip) {
                        Image(systemName: "crop")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.blue)
                    }

                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            isExpanded.toggle()
                            if isExpanded {
                                offset = .zero
                                lastOffset = .zero
                            }
                        }
                    } label: {
                        Image(systemName: isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.primary)
                    }

                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(UIColor.secondarySystemBackground))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            offset = CGSize(
                                width: lastOffset.width + value.translation.width,
                                height: lastOffset.height + value.translation.height
                            )
                        }
                        .onEnded { _ in
                            lastOffset = offset
                        }
                )

                Divider()

                // Body
                ZStack {
                    if let error = errorMessage {
                        VStack(spacing: 12) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.largeTitle)
                                .foregroundColor(.orange)
                            Text(error)
                                .font(.footnote)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)
                            Button(action: onRetry) {
                                Label("Coba Lagi", systemImage: "arrow.clockwise")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(Color.blue)
                                    .foregroundColor(.white)
                                    .clipShape(Capsule())
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(UIColor.systemBackground))
                    } else if isUploading {
                        VStack(spacing: 12) {
                            ProgressView()
                                .scaleEffect(1.2)
                            Text("Mengirim gambar ke Google Lens...")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(UIColor.systemBackground))
                    } else {
                        LensWebView(controller: webController, result: result)
                    }
                }
            }
            .frame(width: cardWidth, height: cardHeight)
            .background(Color(UIColor.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.primary.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.28), radius: 18, x: 0, y: 8)
            .position(
                x: geo.size.width / 2 + offset.width,
                y: geo.size.height / 2 + offset.height
            )
        }
    }
}
