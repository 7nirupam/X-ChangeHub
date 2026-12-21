# Career Studio · Android test build 8

This build switches the mobile mentor to Gemma 4 31B IT on JarvisLabs. The separate web Studio is unchanged. Build 7 consent does not authorize sending learner data to JarvisLabs. Existing learners should update before using AI.

## Activation

Set JARVISLABS_API_KEY in Supabase Edge Function secrets for xchangehub. Never add it to Flutter or commit it. Reopen Career Studio with a premium account. The readiness flag checks secret presence only. A revoked key, exhausted credits or upstream errors can still prevent generation.

For a manual check from the repository root with the same secret available in the shell environment, run the following command. This spends credits on three synthetic requests and checks response structure without writing learner data.

```sh
deno run --node-modules-dir=none --allow-env=JARVISLABS_API_KEY --allow-net=models.jarvislabs.net supabase/scripts/check_jarvislabs.ts
```

With a premium test account, consent to JarvisLabs, generate a lesson, submit the quiz, ask a follow-up and submit practice work. Reopen the screen to verify saved progress. Confirm free accounts can use daily practice without AI. To disable new AI requests, remove the secret.

The server limits output to 4096 tokens per lesson and 1200 per chat or assignment review. The existing daily quota applies. Monitor the shared JarvisLabs wallet and actual token usage before wider rollout.
