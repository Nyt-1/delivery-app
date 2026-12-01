import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Order.createdAt, order: .reverse) private var orders: [Order]

    @State private var filter: OrderStatus = .pending
    @State private var showingAdd = false
    @State private var editingOrder: Order?

    // Ticket scanning
    @State private var showingScanner = false
    @State private var readingTicket = false
    @State private var scannedTicket: ScannedTicket?
    @State private var scanError: String?

    // Deleting
    @State private var orderToDelete: Order?
    @State private var confirmingDeleteAll = false

    private var filteredOrders: [Order] {
        orders.filter { $0.status == filter }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Tab order matches swipe direction: swipe left → Delivered (left tab),
                // swipe right → Couldn't deliver (right tab). Pending sits in the middle.
                Picker("Status", selection: $filter) {
                    ForEach([OrderStatus.delivered, .pending, .failed]) { status in
                        Text(status.rawValue).tag(status)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                List {
                    ForEach(filteredOrders) { order in
                        OrderRow(order: order)
                            .contentShape(Rectangle())
                            .onTapGesture { editingOrder = order }
                            .contextMenu {   // long-press
                                Button("Edit", systemImage: "pencil") { editingOrder = order }
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    orderToDelete = order
                                }
                            }
                            // Swiping left moves an order one tab to the left;
                            // swiping right moves it one tab to the right.
                            .swipeActions(edge: .trailing) {   // swipe left
                                switch order.status {
                                case .pending:
                                    Button { order.status = .delivered } label: {
                                        Label("Delivered", systemImage: "checkmark")
                                    }
                                    .tint(.green)
                                case .failed:
                                    Button { order.status = .pending } label: {
                                        Label("Pending", systemImage: "arrow.uturn.backward")
                                    }
                                    .tint(.blue)
                                case .delivered:
                                    EmptyView()
                                }
                            }
                            .swipeActions(edge: .leading) {    // swipe right
                                switch order.status {
                                case .pending:
                                    Button { order.status = .failed } label: {
                                        Label("Couldn't deliver", systemImage: "xmark")
                                    }
                                    .tint(.orange)
                                case .delivered:
                                    Button { order.status = .pending } label: {
                                        Label("Pending", systemImage: "arrow.uturn.backward")
                                    }
                                    .tint(.blue)
                                case .failed:
                                    EmptyView()
                                }
                            }
                    }
                }
                .overlay {
                    if filteredOrders.isEmpty {
                        ContentUnavailableView("No \(filter.rawValue.lowercased()) orders",
                                               systemImage: "tray")
                    }
                }
            }
            .navigationTitle("Orders")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Add sample order", systemImage: "plus.square.on.square", action: addSample)
                        Divider()
                        Button("Delete all \(filter.rawValue.lowercased()) orders",
                               systemImage: "trash", role: .destructive) {
                            confirmingDeleteAll = true
                        }
                        .disabled(filteredOrders.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: startScan) {
                        Image(systemName: "doc.viewfinder")
                    }
                    .accessibilityLabel("Scan ticket")
                    Button { showingAdd = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add order")
                }
            }
            .confirmationDialog("Delete this order?",
                                isPresented: Binding(get: { orderToDelete != nil },
                                                     set: { if !$0 { orderToDelete = nil } }),
                                titleVisibility: .visible,
                                presenting: orderToDelete) { order in
                Button("Delete", role: .destructive) { context.delete(order) }
            } message: { order in
                Text("\(order.customerName.isEmpty ? "This order" : order.customerName) will be removed. This can't be undone.")
            }
            .confirmationDialog("Delete all \(filteredOrders.count) \(filter.rawValue.lowercased()) orders?",
                                isPresented: $confirmingDeleteAll,
                                titleVisibility: .visible) {
                Button("Delete \(filteredOrders.count) orders", role: .destructive) {
                    for order in filteredOrders { context.delete(order) }
                }
            } message: {
                Text("Only orders on the \(filter.rawValue) tab are removed. This can't be undone.")
            }
            .overlay {
                if readingTicket {
                    ProgressView("Reading ticket…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .sheet(isPresented: $showingAdd) {
                OrderFormView()
            }
            .sheet(item: $editingOrder) { order in
                OrderFormView(order: order)
            }
            .sheet(item: $scannedTicket) { ticket in
                OrderFormView(scanned: ticket)
            }
            .fullScreenCover(isPresented: $showingScanner) {
                TicketScannerView(
                    onFinish: { pages in
                        showingScanner = false
                        readTicket(pages)
                    },
                    onCancel: { showingScanner = false },
                    onError: { error in
                        showingScanner = false
                        scanError = error.localizedDescription
                    }
                )
                .ignoresSafeArea()
            }
            .alert("Can't scan", isPresented: Binding(
                get: { scanError != nil },
                set: { if !$0 { scanError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(scanError ?? "")
            }
        }
    }

    private func startScan() {
        if TicketScannerView.isSupported {
            showingScanner = true
        } else {
            scanError = "Ticket scanning needs a device with a camera."
        }
    }

    /// Reads the scanned pages, then opens the confirm screen. Nothing is saved here.
    private func readTicket(_ pages: [UIImage]) {
        readingTicket = true
        Task {
            defer { readingTicket = false }
            do {
                let lines = try await TicketTextRecognizer.recognizeLines(in: pages)
                scannedTicket = TicketParser.parse(lines: lines)
            } catch {
                scanError = "Couldn't read the ticket: \(error.localizedDescription)"
            }
        }
    }

    /// Adds one fake Chicago-area order, avoiding names already in the list.
    private func addSample() {
        let usedNames = Set(orders.map(\.customerName))
        context.insert(SampleOrders.random(excludingNames: usedNames))
    }
}

struct OrderRow: View {
    let order: Order

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(order.customerName).font(.headline)
                Spacer()
                Text(order.total, format: .currency(code: "USD"))
            }
            Text(order.address)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack {
                if !order.restaurantName.isEmpty {
                    Text(order.restaurantName)
                }
                Text(order.paymentMethod.rawValue)
                if order.tip > 0 {
                    Text("Tip \(order.tip, format: .currency(code: "USD"))")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Order.self, inMemory: true)
}
