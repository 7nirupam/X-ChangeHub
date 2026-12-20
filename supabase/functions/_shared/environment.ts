export function firebaseProject(
  url: string | undefined,
  requested: string | undefined,
) {
  const prod = "xchangehub-f61be";
  if (!url) return prod; // isolated tests without a backend
  if (url === "https://upctrgobbtdcuedvgauo.supabase.co") {
    if (requested && requested !== prod) {
      throw Error("Mismatched production identity");
    }
    return prod;
  }
  if (
    !requested || requested === prod ||
    !/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(requested)
  ) throw Error("Staging requires a separate Firebase project");
  return requested;
}
