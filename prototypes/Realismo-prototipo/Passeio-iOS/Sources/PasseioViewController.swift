import UIKit
import SceneKit
final class PasseioViewController: UIViewController {
    private let sceneView = SCNView()
    private let cameraNode = SCNNode()
    private let joystick = JoystickView()
    private let hint = UILabel()
    private var navigation = Navigation()
    private var displayLink: CADisplayLink?
    private var clock = WalkFrameClock()
    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(look(_:)))
    private var ready = false
    private var lifecycle = WalkLifecycle()
    private var loading = false
    private var loadGeneration = 0
    private let snapshotKey = "passeio.navigation.v1"
    private var lastSaved: WalkSnapshot?
    private var lastSaveTime: CFTimeInterval = 0
    override var prefersStatusBarHidden: Bool { true }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        sceneView.translatesAutoresizingMaskIntoConstraints = false
        sceneView.backgroundColor = .black
        sceneView.antialiasingMode = .multisampling2X
        sceneView.preferredFramesPerSecond = 60
        sceneView.rendersContinuously = false
        view.addSubview(sceneView)
        pan.maximumNumberOfTouches = 1
        sceneView.addGestureRecognizer(pan)
        joystick.translatesAutoresizingMaskIntoConstraints = false
        joystick.isUserInteractionEnabled = false
        view.addSubview(joystick)
        hint.translatesAutoresizingMaskIntoConstraints = false
        hint.text = "Carregando o passeio..."
        hint.textColor = .white
        hint.font = .systemFont(ofSize: 14, weight: .medium)
        hint.textAlignment = .center
        hint.numberOfLines = 2
        hint.backgroundColor = UIColor.black.withAlphaComponent(0.62)
        hint.layer.cornerRadius = 10
        hint.clipsToBounds = true
        view.addSubview(hint)
        let reset = UIButton(type: .system)
        reset.translatesAutoresizingMaskIntoConstraints = false
        reset.setTitle("Reiniciar", for: .normal)
        reset.tintColor = .white
        reset.backgroundColor = UIColor.black.withAlphaComponent(0.62)
        reset.layer.cornerRadius = 10
        reset.addTarget(self, action: #selector(resetPosition), for: .touchUpInside)
        view.addSubview(reset)
        let stats = UIButton(type: .system)
        stats.translatesAutoresizingMaskIntoConstraints = false
        stats.setTitle("FPS", for: .normal)
        stats.accessibilityLabel = "Mostrar ou ocultar estatísticas"
        stats.tintColor = .white
        stats.backgroundColor = UIColor.black.withAlphaComponent(0.62)
        stats.layer.cornerRadius = 10
        stats.addTarget(self, action: #selector(toggleStats), for: .touchUpInside)
        view.addSubview(stats)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            sceneView.leadingAnchor.constraint(equalTo: view.leadingAnchor), sceneView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sceneView.topAnchor.constraint(equalTo: view.topAnchor), sceneView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            joystick.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 18), joystick.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -18),
            joystick.widthAnchor.constraint(equalToConstant: 132), joystick.heightAnchor.constraint(equalToConstant: 132),
            hint.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16), hint.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            hint.trailingAnchor.constraint(equalTo: reset.leadingAnchor, constant: -8), hint.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            reset.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16), reset.topAnchor.constraint(equalTo: hint.topAnchor),
            reset.widthAnchor.constraint(equalToConstant: 84), reset.heightAnchor.constraint(equalToConstant: 44),
            stats.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16), stats.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -18),
            stats.widthAnchor.constraint(equalToConstant: 60), stats.heightAnchor.constraint(equalToConstant: 44)
        ])
        if let data = UserDefaults.standard.data(forKey: snapshotKey),
           let saved = try? JSONDecoder().decode(WalkSnapshot.self, from: data),
           let restored = saved.navigation {
            navigation = restored
            lastSaved = WalkSnapshot(restored)
        }
        for name in [UIScene.didActivateNotification, UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification, UIScene.didDisconnectNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(sceneChanged(_:)), name: name, object: nil)
        }
        loadScene()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        lifecycle.visible = true
        lifecycle.sceneActive = view.window?.windowScene?.activationState == .foregroundActive
        if lifecycle.sceneActive && !ready { loadScene() }
        updateLifecycle()
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        lifecycle.visible = false
        saveNavigation()
        updateLifecycle()
    }
    deinit { NotificationCenter.default.removeObserver(self); displayLink?.invalidate() }
    @objc private func sceneChanged(_ notification: Notification) {
        guard let scene = notification.object as? UIScene, scene === view.window?.windowScene else { return }
        lifecycle.sceneActive = notification.name == UIScene.didActivateNotification
        if !lifecycle.sceneActive { saveNavigation() }
        if lifecycle.visible && lifecycle.sceneActive && !ready { loadScene() }
        updateLifecycle()
    }
    private func updateLifecycle() {
        lifecycle.ready = ready
        let running = lifecycle.running
        sceneView.rendersContinuously = running
        sceneView.isPlaying = running
        sceneView.scene?.isPaused = !running
        joystick.isUserInteractionEnabled = running
        pan.isEnabled = running
        if running && displayLink == nil {
            let target = DisplayLinkTarget(self)
            let link = CADisplayLink(target: target, selector: #selector(DisplayLinkTarget.tick(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        } else if !running {
            displayLink?.invalidate()
            displayLink = nil
            suspendInput()
        }
    }
    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        guard !lifecycle.visible || !lifecycle.sceneActive else { return }
        loadGeneration += 1
        ready = false
        sceneView.pointOfView = nil
        sceneView.scene = nil
        cameraNode.removeFromParentNode()
        hint.text = "Carregando o passeio..."
        updateLifecycle()
    }
    private func saveNavigation() {
        let snapshot = WalkSnapshot(navigation)
        guard snapshot != lastSaved, snapshot.navigation != nil,
              let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: snapshotKey)
        lastSaved = snapshot
    }
    private func loadScene() {
        guard !loading && !ready else { return }
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("assets").path,
              FileManager.default.fileExists(atPath: root + "/materials/park-2k.jpg") else {
            hint.text = "Assets não encontrados"
            return
        }
        loading = true
        let generation = loadGeneration
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard self != nil else { return }
            let scene = makeTerrace(root: root)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.loading = false
                guard generation == self.loadGeneration else {
                    if self.lifecycle.visible && self.lifecycle.sceneActive { self.loadScene() }
                    return
                }
                self.cameraNode.camera = SCNCamera()
                self.cameraNode.camera?.fieldOfView = 58
                self.cameraNode.camera?.zFar = 150
                scene.rootNode.addChildNode(self.cameraNode)
                self.sceneView.scene = scene
                self.sceneView.pointOfView = self.cameraNode
                self.syncCamera()
                self.ready = true
                self.updateLifecycle()
                self.hint.text = "Arraste o circulo para andar. Arraste a cena para olhar."
            }
        }
    }
    private func syncCamera() {
        cameraNode.position = SCNVector3(Float(navigation.x), 1.7, Float(navigation.z))
        cameraNode.eulerAngles = SCNVector3(Float(navigation.pitch), Float(navigation.yaw), 0)
    }
    fileprivate func tick(_ link: CADisplayLink) {
        guard lifecycle.running, let dt = clock.delta(link.timestamp) else { return }
        navigation.move(forward: -Double(joystick.vector.y), strafe: Double(joystick.vector.x), dt: dt)
        if link.timestamp - lastSaveTime >= 2 {
            saveNavigation()
            lastSaveTime = link.timestamp
        }
        syncCamera()
    }
    @objc private func look(_ recognizer: UIPanGestureRecognizer) {
        guard lifecycle.running else { return }
        let delta = recognizer.translation(in: sceneView)
        navigation.yaw -= Double(delta.x) * 0.005
        navigation.pitch = min(0.85, max(-0.85, navigation.pitch - Double(delta.y) * 0.005))
        recognizer.setTranslation(.zero, in: sceneView)
        syncCamera()
    }
    @objc private func resetPosition() { navigation = Navigation(); joystick.reset(); syncCamera(); saveNavigation() }
    @objc private func toggleStats() { sceneView.showsStatistics.toggle() }
    @objc private func suspendInput() { joystick.reset(); clock.reset() }
}

private final class DisplayLinkTarget: NSObject {
    weak var owner: PasseioViewController?
    init(_ owner: PasseioViewController) { self.owner = owner }
    @objc func tick(_ link: CADisplayLink) { owner?.tick(link) }
}
