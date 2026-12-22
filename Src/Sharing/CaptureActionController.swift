import UIKit
import UniformTypeIdentifiers

final class CaptureActionController: UIViewController
{
    private let message = UILabel()
    private let done = UIButton(type: .system)
    private var succeeded = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        isModalInPresentation = true
        let note = Bundle.main.bundleIdentifier?.hasSuffix(".note") == true
        let title = note ? "New Plenact Note" : "New Plenact Card"
        let heading = UILabel()
        heading.text = title
        heading.font = .preferredFont(forTextStyle: .title2)
        let icon = UIImageView(image: UIImage(systemName: note ? "note.text" : "rectangle.stack.badge.plus"))
        icon.tintColor = .systemTeal
        icon.contentMode = .scaleAspectFit
        icon.heightAnchor.constraint(equalToConstant: 40).isActive = true
        message.text = "Copying your file…"
        message.numberOfLines = 0
        message.textAlignment = .center
        message.font = .preferredFont(forTextStyle: .body)
        done.configuration = .filled()
        done.setTitle("Done", for: .normal)
        done.isHidden = true
        done.addTarget(self, action: #selector(finish), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [icon, heading, message, done])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor, constant: -12)
        ])
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        guard providers.count == 1, let provider = providers.first,
              let root = SharedCapture.inbox else { show(false); return }
        SharedCapture.receive(provider, destination: note ? .note : .card, in: root) { [weak self] saved in
            DispatchQueue.main.async { self?.show(saved) }
        }
    }

    private func show(_ saved: Bool) {
        succeeded = saved
        message.text = saved ? "File copied. Open Plenact to choose a list and tap Add."
            : "Couldn’t copy this file. Try sharing one photo, video, audio file, PDF or Word document. Check available storage and try again."
        done.isHidden = false
    }

    @objc private func finish() {
        if succeeded { extensionContext?.completeRequest(returningItems: nil) }
        else { extensionContext?.cancelRequest(withError: CocoaError(.fileReadUnknown)) }
    }
}
