# Delivery App

Native iOS app (Swift, SwiftUI, SwiftData, iOS 17+) for local family-restaurant
delivery drivers. 

Public repo: never commit keys or real customer data — use fake
data only (e.g. phone numbers like 555-0101).

Claude was used in this project and assisted with code development

## Done

- **Order model** (`Order.swift`): restaurant, customer, address, phone, items,
  notes, total, tip, payment method (cash/card), status
  (pending/delivered/couldn't deliver), created date. Stored with SwiftData.
- **App entry** (`MyApp.swift`): `.modelContainer(for: Order.self)`.
- **Order list** (`ContentView.swift`): segmented filter with tabs in the order
  Couldn't deliver | Pending | Delivered (Pending in the middle), newest first,
  empty-state message.
- **Swipe actions**:
  - Swipe right (a big swipe works) → **Delivered**. On the Delivered tab it
    moves the order back to Pending.
  - Swipe left → shows two buttons: **Couldn't deliver** (orange) and **Delete**
    (red). On the Couldn't deliver tab the orange button is **Pending** instead.
  - A big swipe left triggers Delete, which still asks to confirm first.
- **Add/edit form** (`OrderFormView.swift`): tap **+** to add, tap a row to edit.
- **Delete** (always asks to confirm):
  - Swipe left → Delete (or a big swipe left).
  - Long-press an order → Delete.
  - Open an order → red "Delete Order" button at the bottom.
- **Siri: call next customer** (`CallCustomerIntent.swift`): say "Call my next
  customer in Delivery App" and Siri dials the phone number of stop 1 (the next
  pending order in the route). Replies by voice if there are no pending orders or
  the order has no phone number. iOS shows its normal call prompt. Not yet tested
  on a real phone (the simulator can't place calls).
- **Ticket scanning** (step 2): scan button (document icon, top-right, next to +).
  - `TicketScannerView.swift`: Apple's VisionKit document scanner (auto-crop,
    multi-page).
  - `TicketTextRecognizer.swift`: Vision text recognition, on-device only. Text on
    the same row (item + price) is merged into one line.
  - `TicketParser.swift`: NSDataDetector finds phone and address; simple rules
    guess restaurant (top heading), customer ("Customer:"/"Name:" label, or the
    line above the address), items (lines starting with a quantity or ending in
    a price), total ("Total" line, not "Subtotal"), and notes ("Notes:" label or
    hints like "gate code", "leave at").
  - Always opens a **Confirm Scanned Order** screen with editable prefilled
    fields and the raw scanned text; nothing is saved until you tap Save.
  - Camera permission text is set in the project build settings
    (`INFOPLIST_KEY_NSCameraUsageDescription`).
  - Parser checked against fake sample tickets; camera flow needs a real phone
    (the simulator has no camera and shows a "needs a camera" message).
- **Map tab** (step 3): app now has two tabs, Orders and Map (`RootView.swift`).
  - `MapTabView.swift`: pending orders as numbered pins (stop 1 is green). The
    numbers match the route order.
  - Geocoding: each address is looked up once and latitude/longitude are saved
    on the Order (`latitude`, `longitude`, `geocodedAddress`). Failed lookups are
    not retried until the address is edited; the map shows how many stops
    couldn't be found. Uses `MKGeocodingRequest` on iOS 26+, `CLGeocoder` before.
  - Route order: list-number button (top-right of Map) opens a drag-to-reorder
    list (`RouteOrderView.swift`). Order is saved in `Order.routeIndex`. (See
    "Efficient route order" below for how new stops are placed.)
  - Two buttons for stop 1: "Directions to stop 1" (in-app, see below) and
    "Open in Apple Maps" (turn-by-turn with voice).
  - New Order fields are optional, so orders saved before this step load fine
    (checked in the simulator).
- **Efficient route order** (`RouteOptimizer.swift`, `RouteStart.swift`):
  - Routes start from a **preset start address: 111 S Michigan Ave, Chicago,
    IL 60603** (`RouteStart.presetAddress`). Set `RouteStart.usePresetAddress =
    false` later to start from the phone's live location instead. The Map tab,
    route list, and in-app directions all use this start point (black flag pin).
  - "Efficient" = shortest total straight-line distance from the start through
    every stop (no return trip). Up to 12 stops: exact best order (checks every
    possibility, ~0.1 s). Over 12: nearest-stop-first + 2-opt untangling.
    Tested against brute force on random Chicago-area points.
  - The first time stops are mapped, the whole route is optimized. New orders
    after that are slotted in where they add the least distance, so manual
    drags are kept. The route list's **Optimize** (wand) button re-sorts
    everything, and its footer says whether the current order is the most
    efficient or how many miles longer it is.
  - Straight-line distance ignores one-way streets, the river, highways, etc.
    A later improvement could use real travel times from Apple for small routes.
- **Travel mode** (`TravelMode.swift`): Car / Bike / Walk switch on the Map tab,
  remembered between launches.
  - Route lines between consecutive stops are calculated with MapKit directions
    for that mode (blue car, green bike, purple dotted walking), with total time
    and distance ("Start → 4: about 38 min · 6.2 mi by bike"). Legs that
    can't be routed are counted and flagged.
  - In-app directions and "Open in Apple Maps" both use the same mode (driving,
    cycling, or walking directions).
- **In-app directions** (`DirectionsView.swift`, `LocationProvider.swift`):
  "Directions to stop 1" on the Map tab opens a full-screen view with the
  driver's live location, the route in the chosen travel mode, time · distance ·
  arrival time, and a turn list with the next turn highlighted (auto-scrolls).
  Re-plans the route if the driver is >75 m off it (at most every 15 s).
  Not full navigation (no voice/lane guidance) — "Open in Apple Maps" stays
  available for that. Location permission text is in the build settings
  (`INFOPLIST_KEY_NSLocationWhenInUseUsageDescription`); if location is denied,
  the screen offers Settings and Apple Maps instead. While
  `RouteStart.usePresetAddress` is on, directions start from the preset address
  and no location permission is requested. Checked in the simulator.
- **Sample data**: ⋯ menu (top-left) → "Add sample order" adds **one** random
  fake order from a pool of 12 (`SampleOrders.swift`): Chicago-area addresses
  with city + ZIP (so they map correctly), fictional names and restaurants,
  555-01xx phone numbers, varied items/notes/tips/payment. Names already in the
  list are skipped until all 12 are used.
- Builds cleanly for the iPhone simulator (Xcode 27.2).

## Known issues

- Deployment target is set to iOS 27.2, but the goal is iOS 17+. The app won't
  install on phones running anything older than 27.2 until this is lowered.
  The code only uses iOS 17-safe APIs (newer ones are behind `#available`).
- Not yet tested on a real phone: camera scanning, drag-to-reorder, Apple Maps
  handoff, and live-location directions.
- Addresses typed without a city/ZIP geocode to Apple's best guess, which may be
  far away.

## Next (pick up here)

1. Lower the iOS deployment target to 17.0 and confirm it still builds.
2. Test on a phone (see the checklist in each step above), including Siri calling.
3. Switch the route start from the preset address to live location
   (`RouteStart.usePresetAddress = false`), or let the driver set a start address.
4. Bias address lookups toward the restaurant's area for addresses with no city.
5. Tune the ticket parser against real tickets (use photos with customer details
   faked or blurred — never commit real ones).

## Public repo rules

- No API keys, tokens, or passwords anywhere. The app currently needs none:
  maps, geocoding, directions, and text recognition all use Apple's built-in
  frameworks.
- Only fake data: fictional names and restaurants, 555-01xx phone numbers.
  Sample addresses are real Chicago-area streets so they map correctly; the
  start address is a public landmark (the Art Institute of Chicago).
- Never commit real tickets, scans, screenshots with customer info, or exported
  order data.
- `xcuserdata/`, `.DS_Store`, `DerivedData/`, and `build/` are git-ignored.

## Session log

### 2026-11-29

- **Setup check:** the project had moved from `~/delivery-driver-app/delivery-app`
  to `~/delivery-app`. The existing order model, list, form, swipes, and sample
  button already worked; sample orders were hidden in the ⋯ menu. Found that
  `xcode-select` points at Command Line Tools (see Build tip).
- **Order list:** tabs reordered to Delivered | Pending | Couldn't deliver;
  swipes now move an order one tab in the swipe direction; delete moved off
  swipes (long-press, edit screen, or ⋯ → "Delete all [tab] orders", all with
  confirmation).
- **Ticket scanning:** VisionKit scanner + on-device Vision text recognition +
  parser for restaurant/customer/address/phone/items/total/notes, always
  followed by an editable confirm screen. Camera permission text added.
- **Map tab:** numbered pins for pending orders, addresses geocoded once and
  saved on the order, drag-to-reorder route list, Apple Maps handoff.
- **Sample orders:** "Add sample order" adds one random fake Chicago-area order
  from a pool of 12.
- **Travel mode:** Car / Bike / Walk switch; route lines, time, and distance
  per mode; Apple Maps opens in the same mode.
- **In-app directions:** full-screen route with turn list, next turn
  highlighted, re-plans when off route. Location permission text added.
- **Efficient routing:** stops ordered by shortest distance from a preset start
  (111 S Michigan Ave), exact for ≤12 stops; Optimize button and an efficiency
  note in the route list; new orders slotted in where they add least distance.
- **Public repo audit:** no secrets or real customer data in files or history.
  Open choices for the owner: the first name in the bundle ID
  (`com.nicole.deliverydriver42`), and the personal email on commits (GitHub's
  private no-reply email can hide it going forward).
- **Git:** the owner writes the commit messages and makes all commits. Claude
  never commits or pushes.

### 2026-12-14

- **Order list:** new swipes (right = Delivered; left = Couldn't deliver +
  Delete, big swipe left = Delete with confirmation). Tabs reordered to
  Couldn't deliver | Pending | Delivered.
- **Siri:** "Call my next customer" intent added (`CallCustomerIntent.swift`).
- **Cleanup:** `Order.route(from:)` moved from `MapTabView.swift` into
  `Order.swift`.

## Build tip

`xcode-select` on this Mac points at Command Line Tools, so build with:

```
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project delivery-app.xcodeproj -scheme delivery-app \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
```
