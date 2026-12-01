import SwiftUI
import SwiftData

struct OrderFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let order: Order?              // nil = adding a new order
    let scanned: ScannedTicket?    // set when confirming a scanned ticket

    @State private var restaurantName: String
    @State private var customerName: String
    @State private var address: String
    @State private var phone: String
    @State private var items: String
    @State private var notes: String
    @State private var totalText: String
    @State private var tipText: String
    @State private var paymentMethod: PaymentMethod
    @State private var confirmingDelete = false

    init(order: Order? = nil, scanned: ScannedTicket? = nil) {
        self.order = order
        self.scanned = scanned
        _restaurantName = State(initialValue: order?.restaurantName ?? scanned?.restaurantName ?? "")
        _customerName = State(initialValue: order?.customerName ?? scanned?.customerName ?? "")
        _address = State(initialValue: order?.address ?? scanned?.address ?? "")
        _phone = State(initialValue: order?.phone ?? scanned?.phone ?? "")
        _items = State(initialValue: order?.items ?? scanned?.items ?? "")
        _notes = State(initialValue: order?.notes ?? scanned?.notes ?? "")
        _totalText = State(initialValue: order.map { String($0.total) }
                           ?? scanned?.total.map { String(format: "%.2f", $0) } ?? "")
        _tipText = State(initialValue: order.map { String($0.tip) } ?? "")
        _paymentMethod = State(initialValue: order?.paymentMethod ?? .cash)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let scanned {
                    Section {
                        Label(scanned.rawText.isEmpty
                              ? "No text was found on the ticket. Fill in the order by hand, or cancel and scan again."
                              : "Check every field before saving. Scanning isn't perfect.",
                              systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }
                Section("Order") {
                    TextField("Restaurant", text: $restaurantName)
                    TextField("Items", text: $items, axis: .vertical)
                }
                Section("Customer") {
                    TextField("Name", text: $customerName)
                    TextField("Address", text: $address, axis: .vertical)
                    TextField("Phone", text: $phone)
                        .keyboardType(.phonePad)
                }
                Section("Payment") {
                    TextField("Total", text: $totalText)
                        .keyboardType(.decimalPad)
                    TextField("Tip", text: $tipText)
                        .keyboardType(.decimalPad)
                    Picker("Method", selection: $paymentMethod) {
                        ForEach(PaymentMethod.allCases) { method in
                            Text(method.rawValue).tag(method)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Notes") {
                    TextField("Gate code, special instructions...", text: $notes, axis: .vertical)
                }
                if let scanned, !scanned.rawText.isEmpty {
                    Section {
                        DisclosureGroup("Scanned text") {
                            Text(scanned.rawText)
                                .font(.footnote.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                }
                if order != nil {
                    Section {
                        Button("Delete Order", role: .destructive) {
                            confirmingDelete = true
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .confirmationDialog("Delete this order?", isPresented: $confirmingDelete,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let order { context.delete(order) }
                    dismiss()
                }
            } message: {
                Text("This can't be undone.")
            }
            .navigationTitle(order != nil ? "Edit Order" : scanned != nil ? "Confirm Scanned Order" : "New Order")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(customerName.isEmpty || address.isEmpty)
                }
            }
        }
    }

    private func save() {
        let total = Double(totalText) ?? 0
        let tip = Double(tipText) ?? 0

        if let order {
            order.restaurantName = restaurantName
            order.customerName = customerName
            order.address = address
            order.phone = phone
            order.items = items
            order.notes = notes
            order.total = total
            order.tip = tip
            order.paymentMethod = paymentMethod
        } else {
            let newOrder = Order(restaurantName: restaurantName,
                                 customerName: customerName,
                                 address: address,
                                 phone: phone,
                                 items: items,
                                 notes: notes,
                                 total: total,
                                 tip: tip,
                                 paymentMethod: paymentMethod)
            context.insert(newOrder)
        }
        dismiss()
    }
}
