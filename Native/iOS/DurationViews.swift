import SwiftUI
@testable import HafiLegacy

struct DurationEditor:View {
    @Binding var item:Listing
    let defaultRate:Int
    @Binding var editing:RateDraft?
    var body:some View {
        Section {
            ForEach(item.rates ?? []){r in
                HStack{
                    Button{editing=RateDraft(r)} label:{
                        VStack(alignment:.leading,spacing:5){
                            Text(r.title).font(.headline)
                            Text(r.display()).font(.subheadline)
                            Text(r.detail).foregroundStyle(.secondary).font(.caption)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Toggle(r.title,isOn:Binding(get:{r.enabled},set:{enabled in
                        var change=r;change.enabled=enabled;item.put(change)
                    })).labelsHidden()
                }.padding(.vertical,3)
                .swipeActions{Button("Remove",role:.destructive){item.rates?.removeAll{$0.id==r.id}}}
            }
            Button("Add duration",systemImage:"plus.circle"){
                let used=Set((item.rates ?? []).map{$0.package})
                let unit=RateUnit.allCases.first{!used.contains($0.rawValue)} ?? .day
                editing=RateDraft(ServiceRate(unit:unit,price:0,tax:defaultRate))
            }
        }header:{Text("Duration pricing")} footer:{
            Text(item.timed ? "Tap a duration to edit. Only enabled options can be booked.":"Add a duration to replace the flat price for this service.")
        }
    }
}

struct RateEditor:View {
    @Binding var listing:Listing
    @State var draft:RateDraft
    @Environment(\.dismiss) private var dismiss
    @State private var error=""
    private func field(_ title:String,_ value:Binding<String>,placeholder:String="0",decimal:Bool=false)->some View {
        HStack{
            Text(title);Spacer()
            TextField(placeholder,text:value).multilineTextAlignment(.trailing)
                .keyboardType(decimal ? .decimalPad:.numberPad).accessibilityLabel(title)
        }
    }
    var body:some View {
        NavigationStack{
            Form{
                Section {
                    Picker("Duration",selection:$draft.unit){
                        ForEach(RateUnit.allCases,id:\.self){u in Text(u.rawValue.capitalized).tag(u)}
                    }
                    if draft.unit == .day {field("Days per package",$draft.days,placeholder:"1")}
                    Toggle("Available to book",isOn:$draft.enabled).accessibilityIdentifier("rate-enabled")
                }
                Section {
                    if draft.supportsAuto {
                        Picker("Pricing",selection:$draft.automatic){
                            Text("Manual price").tag(false);Text("Auto calculate").tag(true)
                        }.pickerStyle(.segmented)
                    }
                    field(draft.automatic && draft.supportsAuto ? "Daily price · FBu":"Price · FBu",$draft.price)
                    field("VAT · %",$draft.percent,decimal:true)
                    field("Minimum units",$draft.minimum,placeholder:"1")
                    if let r=draft.value {
                        LabeledContent("Including VAT",value:r.display()).foregroundStyle(Color.hafi).fontWeight(.semibold)
                    }
                }footer:{
                    Text(draft.supportsAuto && draft.automatic ? "Daily price × actual calendar days. The preview uses today as the start date.":"Set the pre-tax price for one duration. Minimum units is the fewest periods a buyer can book.")
                }
                Section{TextField("Short note (optional)",text:$draft.note,axis:.vertical)}
                if !error.isEmpty {Text(error).foregroundStyle(.red)}
                if listing.rates?.contains(where:{$0.id==draft.id})==true {
                    Button("Remove duration",role:.destructive){listing.rates?.removeAll{$0.id==draft.id};dismiss()}
                }
            }.scrollDismissesKeyboard(.interactively)
            .alert("Check this price",isPresented:Binding(get:{!error.isEmpty},set:{if !$0{error=""}})){
                Button("OK",role:.cancel){}
            }message:{Text(error)}
            .navigationTitle("Duration price").navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("Save"){
                    if let message=draft.problem(listing){error=message}
                    else if let rate=draft.value {listing.put(rate);dismiss()}
                }}
            }
        }
    }
}

struct DurationFilter:View {
    @Binding var filter:RateFilter
    var body:some View {
        DisclosureGroup(filter.active ? "Service filters · On":"Service filters"){
            Picker("Pricing type",selection:$filter.type){
                ForEach(RateFilter.names.indices,id:\.self){i in Text(RateFilter.names[i]).tag(i)}
            }
            HStack{
                TextField("Min FBu",text:$filter.low).keyboardType(.numberPad)
                Text("–")
                TextField("Max FBu",text:$filter.high).keyboardType(.numberPad)
            }
            Text(filter.valid ? "Minimum booking total including VAT.":"Check your budget range.")
                .font(.footnote).foregroundStyle(filter.valid ? Color.secondary:Color.red)
            Button("Clear filters"){filter=RateFilter()}
        }
    }
}

struct DurationChoices:View {
    let item:Listing
    @Binding var selected:String?
    var body:some View {
        Section{
            ForEach(item.activeRates){r in
                let checked=r.id==(selected ?? item.cheapest()?.id)
                Button{selected=r.id} label:{
                    HStack{
                        VStack(alignment:.leading,spacing:6){
                            Text(r.title).font(.headline)
                            Text(ServiceRate.money(r.amount())+(r.minimum>1 ? " / "+r.label(r.minimum):"")).font(.title3.bold()).foregroundStyle(Color.hafi)
                            Text(r.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName:checked ? "checkmark.circle.fill":"circle").font(.title2)
                            .contentTransition(.identity).foregroundStyle(checked ? Color.hafi:.secondary)
                    }.padding(.vertical,6).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(checked ? .isSelected:[])
            }
            if item.activeRates.isEmpty {Text("No active durations")}
        }header:{Text("Choose a duration")}footer:{Text("Starting totals include VAT and minimum units. Day-based prices use today’s date until you choose a start.")}
    }
}
