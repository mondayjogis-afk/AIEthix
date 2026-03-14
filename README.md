
## Core concepts
- Membership: Open—any principal can self-register. Each member has one vote.
- AI decisions: Metadata-only records for transparency (no PII, store hashes/buffers).
- Proposals: Two simple actions are supported:
  - Approve a submitted decision (marks it as approved on-chain)
  - Set or update a policy key/value pair (DAO policy registry)
- Voting: Yes/No voting with a fixed period in blocks. After the deadline, anyone can execute a passing proposal to apply the action.

## Contract summary
- No cross-contract calls or traits.
- One contract: `ai-ethix.clar`
- Clean, simple, and uses only core Clarity primitives (maps, data vars, read-only/public functions).

## Data model (high level)
- `members`: principal -> uint (block-height when joined)
- `decisions`: uint -> { submitter, model-id, input-hash, output-hash, rationale-hash, timestamp, approved, pending }
- `proposals`: uint -> { proposer, title, details-hash, action, decision-id, policy-key, policy-value, created-at, deadline, yes, no, executed }
- `votes`: { proposal-id, voter } -> bool

## Governance flow
1. A user calls `register-member` to become a member.
2. A member calls `submit-decision` with decision metadata.
3. A member proposes either to approve a decision or set a policy.
4. Members vote Yes/No until the deadline.
5. After the deadline, anyone can call `execute` to apply the action if Yes > No.

## Development
- Built with Clarinet.
- Run `clarinet check` to verify syntax and type checks.
- No cross-contract calls, no traits.

