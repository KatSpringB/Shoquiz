//
//  CarPlaySceneDelegate.swift
//  CarPlaySceneDelegate
//
//  Created by kat.
//
#if os(iOS) && !targetEnvironment(macCatalyst)
import CarPlay
import UIKit

@available(iOS 26.4, *)
@MainActor
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var coordinator: CarPlayVoiceQuizCoordinator?

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        CarPlayVoiceStatusCenter.shared.connect()
        let coordinator = CarPlayVoiceQuizCoordinator(interfaceController: interfaceController)
        self.coordinator = coordinator
        coordinator.presentHome()
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        coordinator?.disconnect()
        coordinator = nil
        CarPlayVoiceStatusCenter.shared.disconnect()
    }
}
#endif
