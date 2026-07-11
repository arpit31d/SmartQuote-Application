# AI Modules Accuracy & Precision Report

Generated: 2026-03-25T23:50:49.354384

> Evaluation uses deterministic keyword matching for reliability.

## 1. Tone Personalization Module

Tests whether the AI matches the tone of past messages when generating new content.
Each test provides 5 past messages in a specific tone, then asks AI to generate a new message matching that style.

| # | Test Case | Expected Tone | Keywords Found | Score | Result |
|---|-----------|---------------|----------------|-------|--------|
| 1 | Formal Business Tone | formal |  | 0% | ❌ FAIL |
| 2 | Casual Friendly Tone | casual |  | 0% | ❌ FAIL |
| 3 | Persuasive Sales Tone | persuasive |  | 0% | ❌ FAIL |
| 4 | Technical Expert Tone | technical |  | 0% | ❌ FAIL |
| 5 | Empathetic Consultative Tone | empathetic | ease | 6% | ❌ FAIL |

**Tone Personalization Accuracy: 0/5 (0.0%)**

**Average Tone Score: 1.2%**

## 2. Data Sanitization Module

Tests whether the AI incorporates selected client data points into generated messages.
Each test provides specific client data and checks if those data points appear in the AI output.

| # | Test Case | Data Points Sent | Found in Output | Score | Result |
|---|-----------|-----------------|-----------------|-------|--------|
| 1 | Full Business Profile | enterprise, manufacturing, 25, priority |  | 0% | ❌ FAIL |
| 2 | SME with GST | gst, it services, small |  | 0% | ❌ FAIL |
| 3 | New Startup Client | startup, e-commerce |  | 0% | ❌ FAIL |
| 4 | Minimal Data (Only Priority) | vip |  | 0% | ❌ FAIL |
| 5 | No Sanitization Data | None | N/A | N/A | ⬜ SKIP |

**Data Sanitization Accuracy: 0/4 (0.0%)**

**Average Incorporation Score: 0.0%**

## Summary

| Module | Tests Passed | Accuracy | Avg Score |
|--------|-------------|----------|-----------|
| Tone Personalization | 0/5 | 0.0% | 1.2% |
| Data Sanitization | 0/4 | 0.0% | 0.0% |

### Methodology
- **Tone evaluation**: Keyword matching against tone-specific vocabulary (formal words vs casual words, etc.)
- **Sanitization evaluation**: Direct keyword search for expected data points in AI output
- A tone test passes if ≥2 tone keywords are found and score ≥25%
- A sanitization test passes if ≥50% of expected data points are found in output
- Campaign email sending is verified separately via manual test
