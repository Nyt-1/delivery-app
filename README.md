# Delivery App

A native iOS app (Swift, SwiftUI, SwiftData) for local family-restaurant delivery
drivers. Track orders, scan paper tickets, plan an efficient route, get
directions, and call customers by voice. Everything runs on Apple's built-in
frameworks, so there are no accounts, servers, or API keys.

> Claude was used in this project and assisted with code development.

> **Public repo:** never commit keys or real customer data. Use fake data only
> (e.g. phone numbers like 555-0101). See [Public repo rules](#public-repo-rules).

## Features

### Orders tab

- **Order list** (`ContentView.swift`): tabs for **Couldn't deliver | Pending |
  Delivered**, newest first, with an empty-state message. New orders start in
  Pending.
- **Swipe actions**
  - Swipe right (a big swipe works) → **Delivered**. On the Delivered tab, this
    moves the order back to Pending.
  - Swipe left → two buttons: **Couldn't deliver** (orange) and **Delete** (red).
    On the Couldn't deliver tab, the orange button is **Pending** instead.
  - A big swipe left triggers **Delete**.
- **Add / edit** (`OrderFormView.swift`): tap **+** to add, tap a row to edit.
- **Delete** always asks to confirm. Ways to delete: swipe left, long-press an
  order, or open an order and tap the red "Delete Order" button.
- **Order model** (`Order.swift`): restaurant, customer, address, phone, items,
  notes, total, tip, payment method (cash/card), status, created date, plus
  saved map fields (latitude, longitude, geocoded address, route position).
  Stored with SwiftData. The map fields are optional, so older saved orders load
  fine.

### Ticket scanning

Scan button (document icon, top-right, next to **+**).

- `TicketScannerView.swift`: Apple's VisionKit document scanner (auto-crop,
  multi-page).
- `TicketTextRecognizer.swift`: Vision text recognition, on-device only. Text on
  the same row (item + price) is merged into one line.
- `TicketParser.swift`: guesses the fields from the text.
  - Phone and address come from `NSDataDetector`.
  - Restaurant is the top heading.
  - Customer comes from a "Customer:" / "Name:" label, or the line above the
    address.
  - Items are lines that start with a quantity or end in a price.
  - Total is the "Total" line (not "Subtotal").
  - Notes come from a "Notes:" label or hints like "gate code" and "leave at".
- Always opens a **Confirm Scanned Order** screen with editable, prefilled fields
  and the raw scanned text. Nothing is saved until you tap Save.
- The camera permission text is set in the project build settings
  (`INFOPLIST_KEY_NSCameraUsageDescription`).

### Map tab (`RootView.swift` holds the two tabs)

- **Pins** (`MapTabView.swift`): pending orders appear as numbered pins that
  match the route order. Stop 1 is green and the start point is a black flag.
- **Geocoding:** each address is looked up once and the coordinates are saved on
  the order. Failed lookups aren't retried until the address is edited, and the
  map shows how many stops couldn't be found. Uses `MKGeocodingRequest` on
  iOS 26+ and `CLGeocoder` before that.
- **Route order** (`RouteOrderView.swift`): the list button (top-right of the
  map) opens a drag-to-reorder list.
- **Efficient route** (`RouteOptimizer.swift`, `RouteStart.swift`)
  - Routes start from a preset address, 111 S Michigan Ave, Chicago, IL 60603.
    Set `RouteStart.usePresetAddress = false` to start from the phone's live
    location instead.
  - "Efficient" means the shortest total straight-line distance from the start
    through every stop, with no return trip.
  - Up to 12 stops get the exact best order. Beyond 12, it uses nearest-stop-first
    plus 2-opt untangling.
  - The first time stops are mapped, the whole route is optimized. New orders are
    then slotted in where they add the least distance, so manual drags are kept.
  - The route list's **Optimize** (wand) button re-sorts everything, and its
    footer says whether the order is the most efficient or how many miles longer
    it is.
  - Straight-line distance ignores one-way streets, the river, highways, etc.
- **Travel mode** (`TravelMode.swift`): a Car / Bike / Walk switch, remembered
  between launches. Route lines use MapKit directions for that mode, with total
  time and distance. Legs that can't be routed are counted and flagged.
- **Directions to stop 1**
  - **In-app** (`DirectionsView.swift`, `LocationProvider.swift`): a full-screen
    route in the chosen mode, with time, distance, arrival time, and a turn list
    that highlights and auto-scrolls to the next turn. It re-plans if the driver
    is more than 75 m off the route (at most every 15 s). It isn't full
    navigation (no voice or lane guidance).
  - **Open in Apple Maps:** turn-by-turn with voice, in the same travel mode.
  - While `RouteStart.usePresetAddress` is on, directions start from the preset
    address and no location permission is requested. The location permission text
    is `INFOPLIST_KEY_NSLocationWhenInUseUsageDescription`.

### Siri

`CallCustomerIntent.swift`: say **"Call my next customer in Delivery App"** and
Siri dials the phone number of stop 1, the next pending order in the route
(`Order.route(from:)` in `Order.swift`). It replies by voice if there are no
pending orders or the order has no phone number. iOS shows its normal call
prompt. No setup is needed; the phrase works once the app is installed.

### Sample data

⋯ menu (top-left) → **Add sample order** adds one random fake order from a pool
of 12 (`SampleOrders.swift`). They use Chicago-area addresses with city and ZIP
(so they map correctly), fictional names and restaurants, and 555-01xx phone
numbers. Names already in the list are skipped until all 12 are used.

## Build and run

Requires Xcode (last built with 27.2) and the iPhone simulator. `xcode-select` on
this Mac points at Command Line Tools, so build with:

```
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project delivery-app.xcodeproj -scheme delivery-app \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
```

The simulator has no camera (scanning shows a "needs a camera" message) and
can't place calls.

## Known issues

- The deployment target is iOS 27.2, but the goal is iOS 17+. The app won't
  install on phones running anything older than 27.2 until this is lowered. The
  code only uses iOS 17-safe APIs (newer ones are behind `#available`).
- Not yet tested on a real phone: camera scanning, drag-to-reorder, the Apple
  Maps handoff, live-location directions, and Siri calling.
- Addresses typed without a city/ZIP geocode to Apple's best guess, which may be
  far away.

## Next (pick up here)

1. Lower the iOS deployment target to 17.0 and confirm it still builds.
2. Test on a phone (camera scanning, drag-to-reorder, Apple Maps handoff,
   directions, Siri calling).
3. Switch the route start from the preset address to live location
   (`RouteStart.usePresetAddress = false`), or let the driver set a start address.
4. Bias address lookups toward the restaurant's area for addresses with no city.
5. Tune the ticket parser against real tickets (use photos with customer details
   faked or blurred; never commit real ones).
6. Consider real travel times from Apple for small routes, instead of
   straight-line distance.

## Public repo rules

- No API keys, tokens, or passwords anywhere. The app needs none: maps,
  geocoding, directions, and text recognition all use Apple's built-in
  frameworks.
- Only fake data: fictional names and restaurants, 555-01xx phone numbers.
  Sample addresses are real Chicago-area streets so they map correctly; the start
  address is a public landmark (the Art Institute of Chicago).
- Never commit real tickets, scans, screenshots with customer info, or exported
  order data.
- No personal names in the project. The bundle ID is generic
  (`com.deliverydriver.app`). You may need your own unique ID for signing on a
  real phone.
- Commits use GitHub's private no-reply email. The earliest commits still carry
  an older address; removing it would mean rewriting history.
- `xcuserdata/`, `.DS_Store`, `DerivedData/`, and `build/` are git-ignored.
- The owner writes the commit messages and makes all commits. Claude never
  commits or pushes.

## Changelog

### 2026-12-14

- New swipes: right = Delivered; left = Couldn't deliver + Delete; big swipe
  left = Delete (with confirmation).
- Tabs reordered to Couldn't deliver | Pending | Delivered.
- Removed "Delete all [tab] orders".
- Added the Siri "Call my next customer" intent.
- Moved `Order.route(from:)` into `Order.swift`.
- Bundle ID made generic; git email switched to the no-reply address.

### 2026-11-29

- Built the order model, list, form, and sample orders.
- Added ticket scanning (VisionKit + Vision + parser + confirm screen).
- Added the Map tab: numbered pins, saved geocoding, drag-to-reorder route,
  Apple Maps handoff.
- Added efficient routing from a preset start, with Optimize and an efficiency
  note.
- Added Car / Bike / Walk travel mode and in-app directions.
- Audited the repo for secrets and real customer data (none found).
