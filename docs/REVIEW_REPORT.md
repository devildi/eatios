# Review Report: iOS Port Spec v5.0

## Status Assessment
- **Project Structure**: The `eatios` folder contains a fresh SwiftUI project ("Hello World"). This spec will be the foundation for a greenfield implementation.
- **Completeness**: The spec is well-structured and provides good visual and behavioral details for 90% of the app.

## Critical Findings

### 1. Listening Tab - Transcript Source (High Risk)
- **Issue**: The spec mentions `RSS http://feeds.feedburner.com/tedtalks_audio` as the data source.
- **Verification**: I checked the feed; it **does not contain transcripts**, only audio files and links to TED.com.
- **Implication**: To implement the "Time-Synced Transcript" feature (Highlighted current line, Seek), the app must **scrape** the TED website using the link from the RSS feed.
- **Tech Spec**: Section 4 mentions `SwiftSoup`, which hints at this, but Section 3.2 does not explicitly document the extraction logic (e.g., parsing `__NEXT_DATA__` or specific HTML structure). **Recommendation**: Add a specific "Data Extraction" section for the transcript.

### 2. Profile Tab - Timeline Scale (Medium Risk)
- **Issue**: The spec describes a Custom Canvas Timeline (`Hour Marks`, `Item Placing`).
- **Missing Detail**: It defines `minute` to Y-axis offset but lacks a specific **Scale Factor** (e.g., `1 minute = 2 points`).
- **Recommendation**: Define a constant, e.g., `let pointsPerMinute: CGFloat = 1.0` (which would make a 24h day ~1440pt tall).

### 3. Assets (Low Risk)
- **Issue**: "Vinyl" image, specific icons, and specific standard colors are referenced generally.
- **Recommendation**: Ensure `Assets.xcassets` is populated or provide file paths for:
  - Default Vinyl Cover
  - Placeholder images for Events
  - Custom colors (if not using standard System colors)

## Next Steps Recommendation
1.  **Update Spec**: specific details for Transcript extraction (or assign it as a research sub-task).
2.  **Implementation Plan**:
    - **Phase 1**: Infrastructure (Network, Database/SwiftData, Navigation).
    - **Phase 2**: Feature Implementation (Reading, Listening, Camera, Profile).
    - **Phase 3**: LAN Sync.
