const liveHost = 'upctrgobbtdcuedvgauo.supabase.co';
const liveProject = 'xchangehub-f61be';
const stageMode = String.fromEnvironment('XCH_ENV', defaultValue: 'production');
void checkEnvironment(String mode, String host, String project) {
  if (mode == 'production' && host == liveHost && project == liveProject)
    return;
  if (mode == 'staging' &&
      host != liveHost &&
      RegExp(r'^[a-z0-9]{20}\.supabase\.co$').hasMatch(host) &&
      project != liveProject &&
      RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(project))
    return;
  throw StateError('Backend and Firebase environment mismatch');
}
