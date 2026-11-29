import Foundation
import UIKit
import TelegramCore

/// SoundCloud "vinyl": a spinning record with your accent colours. It shows the cover look and opens the track link
/// in SoundCloud; it does not stream audio by itself.
public final class PhantomVinylView: UIView {
    private let disc = CAGradientLayer()
    private let grooves = CAShapeLayer()
    private let label = CAShapeLayer()
    private let hole = CAShapeLayer()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.layer.addSublayer(self.disc)
        self.layer.addSublayer(self.grooves)
        self.layer.addSublayer(self.label)
        self.layer.addSublayer(self.hole)
        self.disc.type = .conic
        self.disc.startPoint = CGPoint(x: 0.5, y: 0.5)
        self.disc.endPoint = CGPoint(x: 0.5, y: 0.0)
        self.grooves.fillColor = nil
        self.grooves.strokeColor = UIColor(white: 1.0, alpha: 0.08).cgColor
        self.grooves.lineWidth = 0.8
        self.hole.fillColor = UIColor.black.cgColor
        self.applyPalette(PhantomLook.currentPalette)
    }

    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public func applyPalette(_ palette: PhantomPalette) {
        self.disc.colors = [UIColor(white: 0.05, alpha: 1).cgColor, UIColor(white: 0.16, alpha: 1).cgColor, UIColor(white: 0.05, alpha: 1).cgColor, UIColor(white: 0.14, alpha: 1).cgColor, UIColor(white: 0.05, alpha: 1).cgColor].map { $0 }
        self.label.fillColor = palette.accent.cgColor
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(self.bounds.width, self.bounds.height)
        let frame = CGRect(x: (self.bounds.width - side) / 2, y: (self.bounds.height - side) / 2, width: side, height: side)
        self.disc.frame = frame
        self.disc.cornerRadius = side / 2
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let path = UIBezierPath()
        var r = side * 0.2
        while r < side * 0.48 {
            path.append(UIBezierPath(arcCenter: center, radius: r, startAngle: 0, endAngle: .pi * 2, clockwise: true))
            r += side * 0.035
        }
        self.grooves.frame = self.bounds
        self.grooves.path = path.cgPath
        self.label.path = UIBezierPath(arcCenter: center, radius: side * 0.16, startAngle: 0, endAngle: .pi * 2, clockwise: true).cgPath
        self.hole.path = UIBezierPath(arcCenter: center, radius: side * 0.025, startAngle: 0, endAngle: .pi * 2, clockwise: true).cgPath
        self.label.frame = self.bounds
        self.hole.frame = self.bounds
    }

    /// Starts / resumes the rotation, or freezes the record where it is (no jump back to angle 0).
    public func setSpinning(_ spinning: Bool) {
        if spinning {
            if self.layer.animation(forKey: "phantom.spin") == nil {
                let a = CABasicAnimation(keyPath: "transform.rotation.z")
                a.fromValue = 0
                a.toValue = Double.pi * 2
                a.duration = 3.2
                a.repeatCount = .infinity
                a.isRemovedOnCompletion = false
                self.layer.add(a, forKey: "phantom.spin")
            }
            if self.layer.speed == 0.0 {
                let pausedTime = self.layer.timeOffset
                self.layer.speed = 1.0
                self.layer.timeOffset = 0.0
                self.layer.beginTime = 0.0
                self.layer.beginTime = self.layer.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
            }
        } else if self.layer.animation(forKey: "phantom.spin") != nil, self.layer.speed != 0.0 {
            let pausedTime = self.layer.convertTime(CACurrentMediaTime(), from: nil)
            self.layer.speed = 0.0
            self.layer.timeOffset = pausedTime
        }
    }

    /// Removes the animation completely (used when the player is closed).
    public func stop() {
        self.layer.removeAnimation(forKey: "phantom.spin")
        self.layer.speed = 1.0
        self.layer.timeOffset = 0.0
        self.layer.beginTime = 0.0
    }
}
