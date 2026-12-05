// DEV ONLY (test rig). Entity lifecycle hook for the test lane, same mechanism as World Builder's EntityBuilder
// (psiberx Codeware callback system). The callbacks are empty: lane.lua Observe()s OnAssemble and adds the collider there,
// before the entity is attached. Install to r6/scripts/CyberfallLane/ next to Codeware; never shipped with the mod.
@if(ModuleExists("Codeware"))
public class CfLaneBuilder extends ScriptableService {
    private func Initialize() {
        GameInstance.GetCallbackSystem().RegisterCallback(n"Entity/Initialize", this, n"OnAssemble");
        GameInstance.GetCallbackSystem().RegisterCallback(n"Entity/Attached", this, n"OnAttached");
    }

    private cb func OnAttached(event: ref<EntityLifecycleEvent>) {}
    private cb func OnAssemble(event: ref<EntityLifecycleEvent>) {}
}
