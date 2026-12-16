# InBodySimpleTracker engineering contract
Read docs/engineering-readiness.md and docs/data-storage-privacy.md before changing data flows.
- Private Health is device-local only. Do not transmit observations, notes, exports, identifiers, file paths, or backup contents to Firebase, analytics, CI artifacts or logs.
- All fixtures and golden screenshots must be synthetic. No personal data, report scans or videos in Git.
- Do not enable HEALTH_VAULT_VERIFIED without real native-device acceptance, documented separately.
- Validate every report and obtain explicit review before persistence; no synthetic zero or current date for unknown values.
- Preserve idempotent writes and owner-only access. Never delete a managed video on an uncertain metadata result or delete a user-owned original.
- Keep HealthKit page writes and anchor advancement atomic; incomplete imports invisible; restore authenticated and transactional.
- Run the quality workflow or equivalent commands and record exact evidence. No threshold weakening or claiming pending checks passed.
- No merge, production deployment, Firebase rules rollout or release-flag changes without owner approval.
