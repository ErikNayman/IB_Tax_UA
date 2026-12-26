#!/bin/bash
set -euo pipefail
python3 - <<'STAGE'
import pathlib,os,plistlib
base=pathlib.Path.home()/'Library/Developer/CoreSimulator/Devices'/os.environ['UDID']/'data/Containers/Shared/AppGroup'
for f in base.glob('*/.com.apple.mobile_container_manager.metadata.plist'):
    ident=plistlib.loads(f.read_bytes()).get("MCMMetadataIdentifier","")
    if "localstorage" in ident.lower():
        folder=f.parent/"File Provider Storage"/"Reports"
        folder.mkdir(parents=True,exist_ok=True)
        print("Staging",folder)
        header="Trades,Header,Asset Category,Currency,Symbol,Date/Time,Quantity,T. Price,Proceeds,Comm/Fee,Code,Realized P/L\n"
        for i,r in enumerate(["2024-01-02,10,100,-1000,-10,O,0","2025-05-05,10,110,-1100,-10,O,0","2026-01-15,-15,120,1800,-15,C,220"]):
            (folder/f"Year{2024+i}.csv").write_text(header+"Trades,Data,Stocks,USD,ABC,"+r+"\n")
STAGE
mkdir -p HugsTest && cd HugsTest
if ! ruby -rxcodeproj -e 'puts Xcodeproj::VERSION'; then
  gem install --user-install xcodeproj --no-document
fi
cat > Share.plist <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>UIFileSharingEnabled</key><true/><key>LSSupportsOpeningDocumentsInPlace</key><true/></dict></plist>
XML
cat > Sample.swift <<'SWIFT'
import SwiftUI
@main struct Sample: App {
    var body: some Scene {
        WindowGroup {
            Text("HugsTest").onAppear {
                let header = "Trades,Header,Asset Category,Currency,Symbol,Date/Time,Quantity,T. Price,Proceeds,Comm/Fee,Code,Realized P/L\n"
                let rows = [
                    "Trades,Data,Stocks,USD,ABC,2024-01-02,10,100,-1000,-10,O,0\n",
                    "Trades,Data,Stocks,USD,ABC,2025-05-05,10,110,-1100,-10,O,0\n",
                    "Trades,Data,Stocks,USD,ABC,2026-01-15,-15,120,1800,-15,C,220\n"
                ]
                for (i,row) in rows.enumerated() {
                    try! (header+row).write(to:URL.documentsDirectory.appendingPathComponent("Year\(2024+i).csv"),atomically:true,encoding:.utf8)
                }
            }
        }
    }
}
SWIFT
cat > Mobile.swift <<'SWIFT'
import XCTest

final class Mobile: XCTestCase {
    let safari = XCUIApplication(bundleIdentifier:"com.apple.mobilesafari")
    let spring = XCUIApplication(bundleIdentifier:"com.apple.springboard")
    func find(_ text:String, _ root:XCUIApplication? = nil) -> XCUIElement? {
        if root == nil && safari.state != .runningForeground {return nil}
        let items = (root ?? safari).descendants(matching:.any).matching(NSPredicate(format:"label MATCHES[c] %@ OR identifier MATCHES[c] %@", text,text)).allElementsBoundByIndex
        return items.first { $0.isHittable }
    }
    @discardableResult func press(_ text:String, tries:Int=3) -> Bool {
        for _ in 0..<tries {
            if let item=find(text) ?? find(text,spring) {
                print("TAP",item.label)
                item.tap()
                Thread.sleep(forTimeInterval:0.7)
                return true
            }
            Thread.sleep(forTimeInterval:0.5)
        }
        return false
    }
    func dumpUI(_ step:String) {
        print("STATE",step,String(safari.debugDescription.suffix(18000)))
    }
    func testDownload() throws {
        continueAfterFailure=false
        let app=XCUIApplication()
        app.launch()
        sleep(10)
        safari.launch()
        XCUIDevice.shared.system.open(URL(string:"https://eriknayman.github.io/IB_Tax_UA/")!)
        if !safari.wait(for:.runningForeground,timeout:30) {safari.activate()}
        sleep(6)
        for _ in 0..<3 {
            if find(".*CSV-файли.*") != nil {break}
            if !press("Continue|Not Now|Use Safari|Done|Skip|No Thanks|Maybe Later",tries:1){break}
        }
        dumpUI("start")
        if find(".*CSV-файли.*")==nil {safari.swipeUp()}
        var imported=false
        if press(".*CSV-файли.*") {
            sleep(2)
            press("Choose Files|Choose File|Choose from Files",tries:1)
            dumpUI("picker")
            if find("Year2024.*")==nil {
                press("Browse",tries:2)
                if find("On My iPhone")==nil && find("HugsTest")==nil {press("Browse",tries:1)}
                press("On My iPhone",tries:2)
                if !press("Reports.*",tries:1) {press("HugsTest.*",tries:3)}
            }
            dumpUI("files")
            if find("Year2024.*") != nil {
                if !press("Select All",tries:1) {
                    if find("Select") == nil {
                        if press("More|More Options|More Actions|Actions|ellipsis.circle|More.*",tries:1) {
                            dumpUI("menu")
                            if !press("Select",tries:1) {safari.coordinate(withNormalizedOffset:CGVector(dx:0.1,dy:0.72)).tap()}
                        }
                    } else {press("Select",tries:1)}
                    if !press("Select All",tries:1) {
                    for y in 2024...2026 {press("Year\(y).*",tries:2)}
                    }
                    dumpUI("selected")
                }
                press("Open|Done|Choose",tries:2)
                sleep(4)
                sleep(6)
                dumpUI("received")
                if find("Розрахувати.*CSV") != nil {
                    let header = "Trades,Header,Asset Category,Currency,Symbol,Date/Time,Quantity,T. Price,Proceeds,Comm/Fee,Code,Realized P/L\n"
                    let rows = ["2024-01-02,10,100,-1000,-10,O,0","2025-05-05,10,110,-1100,-10,O,0","2026-01-15,-15,120,1800,-15,C,220"]
                    let screen=safari.debugDescription
                    for (i,row) in rows.enumerated() {
                        if screen.contains("Year\(2024+i).csv") {continue}
                        print("Recover missing year",i+2024)
                        XCTAssertTrue(press("Вставити текст CSV"))
                        let area=safari.textViews.firstMatch
                        XCTAssertTrue(area.waitForExistence(timeout:5))
                        area.tap()
                        area.typeText(header+"Trades,Data,Stocks,USD,ABC,"+row)
                        press("Done",tries:1)
                        if !press("Додати текст.*") {safari.swipeUp();XCTAssertTrue(press("Додати текст.*"))}
                    }
                    dumpUI("review")
                    XCTAssertTrue(press("Розрахувати.*3 CSV"))
                    sleep(15)
                }
                if find(".*CSV-файли.*") != nil {
                    print("RETRY individual files")
                    press(".*CSV-файли.*")
                    sleep(2)
                    if find("Year2024.*")==nil {press("Browse",tries:1);press("On My iPhone",tries:1);if !press("Reports.*",tries:1) {press("HugsTest.*",tries:1)}}
                    press("Year2024.*")
                    press("Open|Done|Choose",tries:2)
                    sleep(8)
                }
                for y in 2025...2026 {
                    if find("Додати історію") == nil {safari.swipeDown();sleep(2)}
                    if find("Додати історію") == nil {break}
                    dumpUI("partial")
                    press("Додати історію")
                    sleep(2)
                    if find("Year\(y).*")==nil {press("Browse",tries:1);press("On My iPhone",tries:1);if !press("Reports.*",tries:1) {press("HugsTest.*",tries:1)}}
                    press("Year\(y).*")
                    press("Open|Done|Choose",tries:2)
                    sleep(8)
                }
                for i in 0..<35 {
                    if find("Експорт|Завантажити розрахунок") != nil {imported=true;break}
                    if i == 8 || i == 20 {safari.swipeDown()}
                    sleep(1)
                }
                dumpUI("import")
                if imported {print("PASS Files import")}
            }
        }
        if !imported {XCTFail("import did not finish");return}
        if !press("Експорт|Завантажити розрахунок"){safari.swipeDown();XCTAssertTrue(press("Експорт|Завантажити розрахунок"))}
        dumpUI("export")
        XCTAssertTrue(press("Excel.*"))
        sleep(2)
        dumpUI("prompt")
        press("Download|Save|Завантажити",tries:4)
        sleep(5)
        dumpUI("after download")
        XCTAssertTrue(imported,"No confirmed native import")
    }
}
SWIFT
ruby -rxcodeproj <<'RB'
p = Xcodeproj::Project.new("HugsTest.xcodeproj")
app=p.new_target(:application,"HugsTest",:ios,"17.0")
ui=p.new_target(:ui_test_bundle,"Mobile",:ios,"17.0")
ui.add_dependency(app)
[[app,"Sample.swift"],[ui,"Mobile.swift"]].each do |t,source|
 t.add_file_references([p.main_group.new_file(source)])
 t.build_configurations.each do |c|
  b=c.build_settings
  b['PRODUCT_BUNDLE_IDENTIFIER']="org.hugs.qa."+t.name
  b['SWIFT_VERSION']='5.0'
  b['GENERATE_INFOPLIST_FILE']='YES'
  b.delete('INFOPLIST_FILE')
  b['TARGETED_DEVICE_FAMILY']='1'
  if t==app
   b['INFOPLIST_FILE']='Share.plist'
   %w[UIFileSharingEnabled LSSupportsOpeningDocumentsInPlace UIApplicationSceneManifest_Generation UILaunchScreen_Generation].each { |k| b['INFOPLIST_KEY_'+k]='YES' }
  else
   b['TEST_TARGET_NAME']='HugsTest'
  end
 end
end
p.save
scheme=Xcodeproj::XCScheme.new
scheme.configure_with_targets(app,ui)
scheme.save_as(p.path,'HugsTest',true)
RB
set +e
xcodebuild -project HugsTest.xcodeproj -scheme HugsTest -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build -parallel-testing-enabled NO test > build.log 2>&1
status=$?
grep -E 'Recover missing|RETRY|TAP |STATE |PASS |WARN |error:|failed|Test Case|Executed|Testing failed|label:|identifier:' build.log | tail -1300
tail -12 build.log
set -e
python3 - <<'PY'
import os,pathlib,zipfile,xml.etree.ElementTree as ET
data=pathlib.Path.home()/'Library/Developer/CoreSimulator/Devices'/os.environ['UDID']/'data'
found=[]
for root,dirs,files in os.walk(data/'Containers'):
    for f in files:
        if f.startswith('Year202') and f.endswith('.csv'):print("Fixture",root,f)
        if 'HUGS' in f and f.endswith('.xlsx'):
            x=pathlib.Path(root)/f
            print("Workbook",x.relative_to(data),x.stat().st_size)
            with zipfile.ZipFile(x) as book:
                assert book.testzip() is None
                sheets=[k for k in book.namelist() if k.startswith('xl/worksheets/sheet')]
                assert len(sheets)>=7
                sheet=ET.fromstring(book.read('xl/worksheets/sheet1.xml'))
                values=[x.text for x in sheet.iter() if x.tag.endswith('}v')]
                print("Summary totals",values[-3:])
                if 'Downloads' in x.parts and '3549.49' in values:found.append(f)
assert found, "Expected saved HUGS Tax workbook with 3549.49 in Downloads"
print("PASS saved workbook from native Files import")
PY
exit "$status"
