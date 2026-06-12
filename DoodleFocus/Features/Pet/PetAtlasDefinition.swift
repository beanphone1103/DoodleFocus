import Foundation

struct PetAtlasDefinition {
    struct State {
        let row: Int
        let frameCount: Int
        let frameInterval: TimeInterval
    }

    let imageName: String
    let columns: Int
    let rows: Int
    let states: [String: State]

    static func definition(for itemID: String?) -> PetAtlasDefinition? {
        switch itemID {
        case "pet_bear":
            return bearHealingFlow
        case "pet_rabbit":
            return rabbitHealingFlow
        default:
            return nil
        }
    }
}

extension PetAtlasDefinition {
    static let bearHealingFlow = PetAtlasDefinition(
        imageName: "bear_healing_flow_spritesheet",
        columns: 8,
        rows: 9,
        states: [
            "idle": State(row: 0, frameCount: 6, frameInterval: 0.34),
            "running-right": State(row: 1, frameCount: 8, frameInterval: 0.18),
            "running-left": State(row: 2, frameCount: 8, frameInterval: 0.18),
            "waving": State(row: 3, frameCount: 4, frameInterval: 0.30),
            "jumping": State(row: 4, frameCount: 5, frameInterval: 0.24),
            "failed": State(row: 5, frameCount: 8, frameInterval: 0.58),
            "waiting": State(row: 6, frameCount: 6, frameInterval: 0.40),
            "running": State(row: 7, frameCount: 6, frameInterval: 0.22),
            "review": State(row: 8, frameCount: 6, frameInterval: 0.30)
        ]
    )

    static let rabbitHealingFlow = PetAtlasDefinition(
        imageName: "rabbit_healing_flow_spritesheet",
        columns: 8,
        rows: 9,
        states: [
            "idle": State(row: 0, frameCount: 6, frameInterval: 0.38),
            "running-right": State(row: 1, frameCount: 8, frameInterval: 0.20),
            "running-left": State(row: 2, frameCount: 8, frameInterval: 0.20),
            "waving": State(row: 3, frameCount: 4, frameInterval: 0.34),
            "jumping": State(row: 4, frameCount: 5, frameInterval: 0.30),
            "failed": State(row: 5, frameCount: 8, frameInterval: 0.58),
            "waiting": State(row: 6, frameCount: 6, frameInterval: 0.44),
            "running": State(row: 7, frameCount: 6, frameInterval: 0.26),
            "review": State(row: 8, frameCount: 6, frameInterval: 0.34)
        ]
    )
}
