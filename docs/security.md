# Security model

## Controls implemented

- role-based authorization plus center/child ownership checks;
- parent family scoping and therapist assignment checks;
- access/refresh JWT separation, issuer/audience/type claims and refresh rotation;
- scrypt password hashing;
- encrypted Google refresh tokens and SMTP passwords;
- signed, expiring Google OAuth state;
- OIDC user email obtained through authenticated userinfo rather than trusting an unverified ID-token decode;
- authenticated clinical-media retrieval with signature/type/size checks on upload;
- request-size cap, bounded in-process rate limiting, request IDs and security headers;
- no wildcard production CORS;
- tenant-scoped Google Calendar credentials and events;
- server-authoritative assessment scoring;
- geofence/time checks for parent attendance;
- database locks/constraints for plan and refresh concurrency;
- sanitized external-provider and internal error responses;
- non-root API container;
- PostgreSQL not exposed to the host by the default Compose file.

## Operational requirements

The in-process rate limiter is suitable for the shipped single-worker container. A horizontally scaled deployment should move rate limiting to a trusted ingress or shared limiter. Enable `TRUST_PROXY` only when that ingress controls forwarding headers.

Terminate TLS before the API, restrict database/network access, rotate secrets, encrypt backups, monitor auth/provider failures and configure retention according to organizational/legal policy. Use private object storage instead of local media volumes when operational requirements demand multi-node durability.

## Secrets

Do not commit `.env`, OAuth secrets, Gemini keys, SMTP passwords, signing keys or production database credentials. Production startup rejects development/default cryptographic secrets.

## Scope

The code hardening in this repository is not a certification, penetration test, medical-device approval, HIPAA/GDPR determination, or substitute for deployment-specific threat modeling and legal review.
