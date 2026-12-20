# Firebase ComponentDiscovery constructs manifest registrars by reflection.
# Keep the class name AND the no-argument constructor in optimized APKs.
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
}
