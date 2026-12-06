import SwiftUI
import UIKit

struct SnipOverlayView: View {
    let snapshot: UIImage
    let onCancel: () -> Void
    let onConfirm: (UIImage) -> Void

    @State private var cropRect: CGRect = .zero
    @State private var dragStartRect: CGRect? = nil
    @State private var initialized = false

    private let minBoxSize: CGFloat = 64

    var body: some View {
        GeometryReader { geo in
            let bounds = CGRect(origin: .zero, size: geo.size)

            ZStack {
                // Captured CBT screen
                Image(uiImage: snapshot)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                // Dimmed mask with transparent cutout
                Canvas { context, size in
                    var path = Path()
                    path.addRect(CGRect(origin: .zero, size: size))
                    path.addRoundedRect(in: cropRect, cornerSize: CGSize(width: 10, height: 10))
                    context.fill(path, with: .color(Color.black.opacity(0.55)), style: FillStyle(eoFill: true))
                }
                .allowsHitTesting(false)

                // Crop frame border + drag center
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.white, lineWidth: 2)
                    .frame(width: max(cropRect.width, 1), height: max(cropRect.height, 1))
                    .position(x: cropRect.midX, y: cropRect.midY)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                if dragStartRect == nil { dragStartRect = cropRect }
                                guard let start = dragStartRect else { return }
                                var newX = start.origin.x + value.translation.width
                                var newY = start.origin.y + value.translation.height
                                newX = max(0, min(newX, bounds.width - start.width))
                                newY = max(0, min(newY, bounds.height - start.height))
                                cropRect = CGRect(x: newX, y: newY, width: start.width, height: start.height)
                            }
                            .onEnded { _ in dragStartRect = nil }
                    )

                // 4 Corner resize handles
                cornerHandle(at: CGPoint(x: cropRect.minX, y: cropRect.minY), bounds: bounds, corner: .topLeft)
                cornerHandle(at: CGPoint(x: cropRect.maxX, y: cropRect.minY), bounds: bounds, corner: .topRight)
                cornerHandle(at: CGPoint(x: cropRect.minX, y: cropRect.maxY), bounds: bounds, corner: .bottomLeft)
                cornerHandle(at: CGPoint(x: cropRect.maxX, y: cropRect.maxY), bounds: bounds, corner: .bottomRight)

                // Top hint pill
                VStack {
                    HStack(spacing: 6) {
                        Image(systemName: "crop")
                            .font(.caption.weight(.semibold))
                        Text("Geser kotak ke soal lalu tekan Scan")
                            .font(.caption.weight(.medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.75))
                    .clipShape(Capsule())
                    .padding(.top, 16)

                    Spacer()

                    // Bottom action bar
                    HStack(spacing: 14) {
                        Button(action: onCancel) {
                            HStack(spacing: 6) {
                                Image(systemName: "xmark")
                                Text("Batal")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color.black.opacity(0.78))
                            .clipShape(Capsule())
                        }

                        Button {
                            onConfirm(snapshot)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "rectangle.dashed")
                                Text("Full")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color.black.opacity(0.78))
                            .clipShape(Capsule())
                        }

                        Button {
                            let cropped = cropSnapshot(snapshot, cropRect: cropRect, viewSize: geo.size)
                            onConfirm(cropped)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                Text("Scan Lens")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .background(Color.blue)
                            .clipShape(Capsule())
                        }
                    }
                    .padding(.bottom, 28)
                }
            }
            .onAppear {
                if !initialized {
                    let w = geo.size.width * 0.82
                    let h = min(geo.size.height * 0.34, 280)
                    cropRect = CGRect(
                        x: (geo.size.width - w) / 2,
                        y: (geo.size.height - h) / 2.3,
                        width: w,
                        height: h
                    )
                    initialized = true
                }
            }
        }
        .ignoresSafeArea()
    }

    private enum Corner {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    private func cornerHandle(at point: CGPoint, bounds: CGRect, corner: Corner) -> some View {
        Circle()
            .fill(Color.white)
            .frame(width: 24, height: 24)
            .overlay(Circle().stroke(Color.blue, lineWidth: 2.5))
            .shadow(radius: 2)
            .position(point)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if dragStartRect == nil { dragStartRect = cropRect }
                        guard let start = dragStartRect else { return }

                        var minX = start.minX
                        var minY = start.minY
                        var maxX = start.maxX
                        var maxY = start.maxY

                        switch corner {
                        case .topLeft:
                            minX = max(0, min(start.minX + value.translation.width, maxX - minBoxSize))
                            minY = max(0, min(start.minY + value.translation.height, maxY - minBoxSize))
                        case .topRight:
                            maxX = min(bounds.width, max(start.maxX + value.translation.width, minX + minBoxSize))
                            minY = max(0, min(start.minY + value.translation.height, maxY - minBoxSize))
                        case .bottomLeft:
                            minX = max(0, min(start.minX + value.translation.width, maxX - minBoxSize))
                            maxY = min(bounds.height, max(start.maxY + value.translation.height, minY + minBoxSize))
                        case .bottomRight:
                            maxX = min(bounds.width, max(start.maxX + value.translation.width, minX + minBoxSize))
                            maxY = min(bounds.height, max(start.maxY + value.translation.height, minY + minBoxSize))
                        }

                        cropRect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                    }
                    .onEnded { _ in dragStartRect = nil }
            )
    }

    private func cropSnapshot(_ image: UIImage, cropRect: CGRect, viewSize: CGSize) -> UIImage {
        guard let cgImage = image.cgImage, viewSize.width > 0, viewSize.height > 0 else {
            return image
        }

        let imgWidth = CGFloat(cgImage.width)
        let imgHeight = CGFloat(cgImage.height)

        // Match .scaledToFill() coordinate mapping
        let scale = max(viewSize.width / imgWidth, viewSize.height / imgHeight)
        let displayedW = imgWidth * scale
        let displayedH = imgHeight * scale
        let offsetX = (displayedW - viewSize.width) / 2
        let offsetY = (displayedH - viewSize.height) / 2

        let pixelX = max(0, (cropRect.origin.x + offsetX) / scale)
        let pixelY = max(0, (cropRect.origin.y + offsetY) / scale)
        let pixelW = min(imgWidth - pixelX, cropRect.width / scale)
        let pixelH = min(imgHeight - pixelY, cropRect.height / scale)

        let pixelRect = CGRect(x: pixelX, y: pixelY, width: max(1, pixelW), height: max(1, pixelH)).integral
        guard let croppedCG = cgImage.cropping(to: pixelRect) else {
            return image
        }
        return UIImage(cgImage: croppedCG, scale: image.scale, orientation: image.imageOrientation)
    }
}
