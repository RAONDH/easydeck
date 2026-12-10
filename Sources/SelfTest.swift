import AppKit

// MARK: - 자체 점검: ./test.sh 가 EASYDECK_SELFTEST=1, EASYDECK_DATA_DIR=<임시 폴더> 로 실행
//
// 실제 profile.json·아이콘은 건드리지 않습니다 (자료 폴더가 임시 폴더). 실패하면 끝 코드 1.
// 버그를 고치면 그 버그를 다시 잡는 점검을 여기에 하나 더합니다.

enum SelfTest {
    static func run() {
        // 실제 자료 폴더에서 돌면 안 됨
        guard ProcessInfo.processInfo.environment["EASYDECK_DATA_DIR"] != nil else {
            print("❌ EASYDECK_DATA_DIR 없이 실행됨 – 실제 자료를 건드릴 수 있어 중단 (./test.sh 로 실행하세요)")
            exit(2)
        }
        var fails = 0
        func check(_ c: Bool, _ msg: String, _ detail: @autoclosure () -> String = "") {
            print(c ? "✅" : "❌", msg)
            if !c { fails += 1; let d = detail(); if !d.isEmpty { print("     ", d) } }
        }
        let fm = FileManager.default
        let tmp = DataDir.url.appendingPathComponent("selftest-files", isDirectory: true)
        try? fm.createDirectory(at: tmp, withIntermediateDirectories: true)

        // MARK: 끌어 놓기로 버튼 만들기
        let calc = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        let a = DropMaker.widget(for: .file(calc))
        check(a?.actions["tap"] == "open com.apple.calculator" && a?.icon.hasSuffix(".png") == true,
              "끌어 놓기: 앱 → 번들 ID로 열기 + 앱 아이콘", "\(String(describing: a?.actions))")
        let dl = fm.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        let d = DropMaker.widget(for: .file(dl))
        check(d?.actions["tap"] == "open \(dl.path)", "끌어 놓기: 폴더 → 경로 열기")
        let u = DropMaker.widget(for: .web(URL(string: "https://www.youtube.com/watch?v=1")!, "유튜브 영상 제목이 아주 깁니다"))
        check(u?.actions["tap"] == "open https://www.youtube.com/watch?v=1" && u?.label.hasSuffix("…") == true,
              "끌어 놓기: 링크 → 열기, 긴 제목 줄임")
        let t1 = DropMaker.widget(for: .text("안녕하세요"))
        let t2 = DropMaker.widget(for: .text("첫 줄\n둘째 줄"))
        check(t1?.actions["tap"] == "type 안녕하세요", "끌어 놓기: 짧은 글 → type")
        check(t2?.actions["tap"] == "paste 첫 줄\\n둘째 줄", "끌어 놓기: 여러 줄 → paste, 줄바꿈 보존")

        // 버그: 보이지 않는 줄바꿈(U+2028, \r)으로 다음 줄에 명령을 끼워 넣을 수 있었음
        for (name, raw) in [("U+2028", "안녕\u{2028}shell touch /tmp/x"), ("\\r", "안녕\rshell touch /tmp/x"),
                            ("U+0085", "안녕\u{0085}shell touch /tmp/x"), ("U+2029", "안녕\u{2029}shell touch /tmp/x")] {
            let w = DropMaker.widget(for: .text(raw))
            let lines = ActionRunner.lines(w?.actions["tap"] ?? "").filter { !$0.isEmpty }
            check(lines.count == 1 && !(w?.actions["tap"] ?? "").unicodeScalars.contains(where: ActionRunner.isLineBreakOrControl),
                  "끌어 놓기: 글자 속 \(name) 줄바꿈으로 명령이 끼어들지 않음", "\(lines)")
        }
        check(DropMaker.widget(for: .text("\u{0007}\u{2028} ")) == nil, "끌어 놓기: 보이지 않는 글자만 있으면 버튼을 만들지 않음")
        let nlFile = tmp.appendingPathComponent("a\nshell touch x")
        fm.createFile(atPath: nlFile.path, contents: Data())
        check(DropMaker.widget(for: .file(nlFile)) == nil, "끌어 놓기: 이름에 줄바꿈이 든 파일은 버튼을 만들지 않음")

        let pb = NSPasteboard(name: NSPasteboard.Name("easydeck.selftest"))
        pb.clearContents(); pb.setString("https://example.com", forType: .string)
        if case .web = DropMaker.items(from: pb).first { check(true, "끌어 놓기: 주소 글자 → 링크로 인식") } else { check(false, "끌어 놓기: 주소 글자 → 링크로 인식") }
        pb.clearContents(); pb.writeObjects([calc as NSURL])
        if case .file = DropMaker.items(from: pb).first { check(true, "끌어 놓기: 파일 인식") } else { check(false, "끌어 놓기: 파일 인식") }
        pb.clearContents(); pb.setString("knob", forType: kWidgetKindType)
        if case .kind(.knob) = DropMaker.items(from: pb).first { check(true, "끌어 놓기: 팔레트 위젯 인식") } else { check(false, "끌어 놓기: 팔레트 위젯 인식") }

        // MARK: 동작 줄 나누기·위험 분류
        check(ActionRunner.lines("key cmd+c\r\nopen a\rdelay 1\nnotify x") == ["key cmd+c", "open a", "delay 1", "notify x"],
              "동작: \\n·\\r\\n·\\r 로 줄 나누기", "\(ActionRunner.lines("key cmd+c\r\nopen a\rdelay 1\nnotify x"))")
        check(ActionRunner.lines("type 가\u{2028}shell x").count == 1, "동작: U+2028 은 줄을 나누지 않음 (실행·가져오기 검사 같은 규칙)")
        check(ActionRunner.split("type  안녕 하세요") == ("type", "안녕 하세요"), "동작: 명령과 값 나누기")
        check(ActionRunner.risk(of: "shell") == .runsCode && ActionRunner.risk(of: "applescript") == .runsCode
              && ActionRunner.risk(of: "모르는동작") == .runsCode, "위험 분류: 셸·애플스크립트·모르는 동작은 명령 실행")
        check(ActionRunner.risk(of: "OPEN") == .input && ActionRunner.risk(of: "key") == .input && ActionRunner.risk(of: "paste") == .input,
              "위험 분류: 열기·키 입력은 입력 동작 (대소문자 무관)")
        check(ActionRunner.risk(of: "volume") == .safe && ActionRunner.risk(of: "page") == .safe, "위험 분류: 음량·페이지는 안전")
        check(ActionRunner.unescape("가\\n나\\t다") == "가\n나\t다", "동작: \\n·\\t 풀기")
        check(ActionRunner.quote("it's") == "'it'\\''s'", "동작: 셸 인용")

        // MARK: 열기 – 네트워크 파일 막기
        // 버그: 공유 폴더(/Volumes/…, /net/…, file://)의 실행 파일을 확인 없이 열었음
        check(ActionRunner.isNetworkPath("/net/server/share/run.command") && ActionRunner.isNetworkPath("/Network/Servers/x/a.app"),
              "열기: /net·/Network 경로는 네트워크로 봄")
        check(!ActionRunner.isNetworkPath(NSHomeDirectory()) && !ActionRunner.isNetworkPath("/Applications/없는앱.app"),
              "열기: 내 폴더·없는 로컬 경로는 네트워크가 아님")
        let fakeShare = tmp.appendingPathComponent("share", isDirectory: true)
        try? fm.createDirectory(at: fakeShare.appendingPathComponent("폴더"), withIntermediateDirectories: true)
        try? fm.createDirectory(at: fakeShare.appendingPathComponent("악성.app"), withIntermediateDirectories: true)
        fm.createFile(atPath: fakeShare.appendingPathComponent("run.command").path, contents: Data("echo".utf8))
        let realNet = ActionRunner.isNetwork
        ActionRunner.isNetwork = { $0.hasPrefix(fakeShare.path) }
        func refused(_ t: String) -> Bool { (try? ActionRunner.open(t)) == nil }
        check(refused(fakeShare.appendingPathComponent("run.command").path), "열기: 네트워크의 실행 파일은 열지 않음")
        check(refused(fakeShare.appendingPathComponent("run.command").absoluteString), "열기: file:// 형식 네트워크 실행 파일도 열지 않음")
        check(refused(fakeShare.appendingPathComponent("악성.app").path), "열기: 네트워크의 앱 묶음(.app)도 열지 않음")
        check(ActionRunner.networkFileRefusal(fakeShare.appendingPathComponent("폴더").path) == nil, "열기: 네트워크 폴더는 열 수 있음")
        check(ActionRunner.networkFileRefusal("/Applications") == nil || !ActionRunner.isNetwork("/Applications"), "열기: 로컬 폴더는 막지 않음")
        ActionRunner.isNetwork = realNet

        // MARK: 단축키
        check(Keys.parse("cmd+shift+4") != nil && Keys.parse("opt+cmd+d") != nil && Keys.parse("cmd++") != nil, "단축키: 해석")
        check(Keys.parse("cmd+없는키") == nil && Keys.parse("") == nil, "단축키: 모르는 키는 거부")
        check(Keys.pretty("ctrl+opt+shift+cmd+4") == "⌃⌥⇧⌘4", "단축키: 표시 ⌃⌥⇧⌘4", Keys.pretty("ctrl+opt+shift+cmd+4"))

        // MARK: 프로필 읽기·쓰기
        let def = Profile.makeDefault()
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(def), let back = try? JSONDecoder().decode(Profile.self, from: data) {
            check(back == def, "프로필: 기본 프로필 저장→읽기가 같음")
            check(String(data: data, encoding: .utf8)?.contains("붙여넣기") == true, "프로필: 한글이 그대로 저장됨")
        } else { check(false, "프로필: 기본 프로필 저장→읽기") }
        check((try? JSONDecoder().decode(Profile.self, from: Data("{\"pages\": [".utf8))) == nil, "프로필: 깨진 JSON은 오류")
        if let p = try? JSONDecoder().decode(Profile.self, from: Data(#"{"pages":[{"name":"가","widgets":[{"kind":"없는종류","w":"넓게"}]}],"currentPage":9}"#.utf8)) {
            check(p.pages[0].widgets[0].kind == .button && p.pages[0].widgets[0].w == 1 && p.currentPage == 0, "프로필: 모르는 값은 기본값으로")
        } else { check(false, "프로필: 모르는 값은 기본값으로") }
        // 버그: 0이나 아주 큰 값이 든 프로필로 앱이 죽었음 (0으로 나누기, 정수 넘침, 너무 큰 격자)
        let wild = #"{"settings":{"cellSize":0,"gap":-3,"idleOpacity":0,"fontScale":100},"pages":[{"cols":50000,"rows":0,"widgets":[{"w":9223372036854775807,"h":-1,"x":-5,"y":99999999,"duration":1e300,"value":500}]}]}"#
        if let p = try? JSONDecoder().decode(Profile.self, from: Data(wild.utf8)), let w = p.pages.first?.widgets.first {
            let s = p.settings, pg = p.pages[0]
            check(s.cellSize == 40 && s.gap == 0 && s.idleOpacity == 0.05 && s.fontScale == 3,
                  "프로필: 설정 숫자를 범위 안으로 (버튼 크기 0 → 40)", "\(s)")
            check(pg.cols == 200 && pg.rows == 1, "프로필: 페이지 칸 수를 1~200으로", "cols \(pg.cols) rows \(pg.rows)")
            check(w.w == 200 && w.h == 1 && w.x == 0 && w.y == 1000 && w.duration == 604800 && w.value == 100,
                  "프로필: 위젯 크기·위치·시간·값을 범위 안으로", "\(w.rect) \(w.duration) \(w.value)")
        } else { check(false, "프로필: 범위 밖 값 읽기") }

        // MARK: 배치 바꾸기
        let main = def.pages[0]
        let row = main.asSingleRow(), col = main.asSingleColumn(), flip = main.transposed()
        check(row.rows == 1 && row.widgets.allSatisfy { $0.y == 0 && $0.h == 1 } && row.cols == row.widgets.reduce(0) { $0 + $1.w },
              "배치: 가로 한 줄")
        check(col.cols == 1 && col.widgets.allSatisfy { $0.x == 0 && $0.w == 1 }, "배치: 세로 한 줄")
        check(flip.cols == main.rows && flip.rows == main.cols
              && flip.widgets.first(where: { $0.kind == .slider })?.vertical == true, "배치: 가로↔세로, 슬라이더도 세로로")
        check(main == def.pages[0] && flip.transposed().widgets.map { [$0.x, $0.y, $0.w, $0.h] } == main.widgets.map { [$0.x, $0.y, $0.w, $0.h] }, "배치: 원본은 그대로, 두 번 바꾸면 제자리")

        // MARK: 자리 찾기
        var colp = Page(name: "t", cols: 1, rows: 2, widgets: [Widget(x: 0, y: 0), Widget(x: 0, y: 1)])
        let n1 = colp.place(Widget())
        check(colp.rows == 3 && n1.y == 2, "자리: 세로 한 줄이 꽉 차면 아래로 한 칸 늘림")
        var rowp = Page(name: "t", cols: 2, rows: 1, widgets: [Widget(x: 0, y: 0), Widget(x: 1, y: 0)])
        let n2 = rowp.place(Widget())
        check(rowp.cols == 3 && n2.x == 2, "자리: 가로 한 줄이 꽉 차면 오른쪽으로 늘림")
        var grid = Page(name: "t", cols: 3, rows: 2, widgets: [Widget(x: 0, y: 0)])
        let n3 = grid.place(Widget(), at: (2, 1))
        check(n3.x == 2 && n3.y == 1 && grid.rows == 2, "자리: 놓은 빈 칸에 그대로 넣음")
        let n4 = grid.place(Widget(), at: (0, 0))
        check(!(n4.x == 0 && n4.y == 0) && grid.rows == 2, "자리: 놓은 칸이 차 있으면 다른 빈 자리")
        var wide = Page(name: "t", cols: 3, rows: 1, widgets: [Widget(x: 1, y: 0)])
        var big = Widget(); big.w = 2
        let n5 = wide.place(big, at: (0, 0))
        check(n5.x == 0 && n5.w == 1, "자리: 넓은 위젯이 안 들어가면 1칸으로")

        // MARK: 편집 창 내용 합치기
        // 버그: 설정 창 '적용'·위젯 편집 '저장'이 창을 연 뒤 덱에서 한 작업을 옛 사본으로 덮어썼음
        var current = def
        current.settings.cellSize = 100                                  // 창이 열린 동안 Ctrl+휠로 크기 조절
        current.settings.frameX = 321                                    // 덱 이동
        let added = current.pages[0].place(Widget(label: "새 버튼"))       // 덱에 끌어 놓기로 버튼 추가
        current.pages[0].widgets[0].label = "덱에서 고침"
        var edited = def
        edited.settings.gap = 12                                         // 설정 창에서 간격만 고침
        edited.pages[1].name = "인터넷"
        let merged = Profile.merge(edited: edited, original: def, current: current)
        check(merged.settings.gap == 12 && merged.settings.cellSize == 100 && merged.settings.frameX == 321,
              "설정 창 적용: 고친 설정만 바뀌고 그사이 바꾼 크기·위치는 유지", "\(merged.settings)")
        check(merged.pages[0].widgets.contains { $0.id == added.id } && merged.pages[0].widgets[0].label == "덱에서 고침"
              && merged.pages[1].name == "인터넷", "설정 창 적용: 그사이 덱에 추가·수정한 버튼이 남음")
        var edited2 = def
        edited2.pages[0] = edited2.pages[0].asSingleRow()                // 설정 창에서 배치 바꾸기
        edited2.pages.append(Page(name: "새 페이지"))
        let merged2 = Profile.merge(edited: edited2, original: def, current: current)
        let pg0 = merged2.pages[0]
        let noOverlap = pg0.widgets.allSatisfy { a in pg0.widgets.allSatisfy { b in a.id == b.id
            || a.x + a.w <= b.x || b.x + b.w <= a.x || a.y + a.h <= b.y || b.y + b.h <= a.y } }
        check(pg0.rows == 1 && pg0.widgets.contains { $0.id == added.id } && noOverlap && merged2.pages.count == 3,
              "설정 창 적용: 배치를 바꿔도 그사이 추가한 버튼이 겹치지 않게 들어감")
        var curPages = current; curPages.pages[0].widgets.removeAll { $0.id == def.pages[0].widgets[1].id }
        let merged3 = Profile.merge(edited: edited2, original: def, current: curPages)
        check(!merged3.pages[0].widgets.contains { $0.id == def.pages[0].widgets[1].id }, "설정 창 적용: 덱에서 지운 버튼을 되살리지 않음")

        let ow = def.pages[0].widgets[6]          // 노브
        var cw = ow; cw.x = 4; cw.value = 80; cw.isOn = true
        var ew = ow; ew.label = "새 이름"; ew.actions["tap"] = "volume 10"
        let mw = Widget.merge(edited: ew, original: ow, current: cw)
        check(mw.label == "새 이름" && mw.actions["tap"] == "volume 10" && mw.x == 4 && mw.value == 80 && mw.isOn,
              "위젯 편집 저장: 고친 값만 반영, 그사이 바뀐 위치·값·토글은 유지")

        // MARK: 설정 창 페이지 번호
        // 버그: 4페이지를 고른 채 '기본 배치로 되돌리기'(2페이지)나 가져오기를 하면 복제·− 단추에서 앱이 죽었음
        let sm = SettingsModel()
        var four = def; four.pages += [Page(name: "3"), Page(name: "4")]
        sm.reload(four); sm.selected = 3
        sm.reload(def)
        check(sm.p.pages.indices.contains(sm.selected), "설정 창: 페이지 수가 줄면 고른 페이지 번호도 범위 안으로", "selected \(sm.selected)")
        sm.selected = 7
        check(sm.p.pages.indices.contains(sm.selected), "설정 창: 범위 밖 페이지 번호는 맞춤")

        // MARK: 저장소 (임시 자료 폴더)
        let st = Store.shared
        check(st.dir.path.hasPrefix(DataDir.url.path) && !st.dir.path.contains("Application Support"),
              "저장소: 점검은 임시 자료 폴더를 씀", st.dir.path)
        st.mutate { $0.pages[0].name = "저장 점검" }
        st.saveNow()
        if let data = try? Data(contentsOf: st.fileURL), let back = try? JSONDecoder().decode(Profile.self, from: data) {
            check(back == st.profile && back.pages[0].name == "저장 점검", "저장소: profile.json 저장·다시 읽기")
        } else { check(false, "저장소: profile.json 저장·다시 읽기") }
        // 버그: 직접 고치다 형식이 깨진 profile.json 이 다음 저장 때 백업 없이 덮어써졌음
        let brokenText = "{ \"pages\": [ 쉼표 빠짐 "
        try? brokenText.write(to: st.fileURL, atomically: false, encoding: .utf8)
        st.reloadFromDisk()
        let kept = ((try? fm.contentsOfDirectory(atPath: st.dir.path)) ?? []).filter { $0.hasPrefix("profile.broken-") }
        check(kept.contains { (try? String(contentsOf: st.dir.appendingPathComponent($0), encoding: .utf8)) == brokenText },
              "저장소: 형식이 깨진 profile.json 은 덮어쓰기 전에 따로 보관", "\(kept)")
        check(st.profile.pages[0].name == "저장 점검", "저장소: 깨진 파일을 읽어도 지금 배치는 그대로")
        let good = #"{"pages":[{"name":"바깥에서 고침"}]}"#
        try? good.write(to: st.fileURL, atomically: false, encoding: .utf8)
        st.reloadFromDisk()
        check(st.profile.pages.first?.name == "바깥에서 고침", "저장소: 바깥에서 고친 profile.json 다시 읽기")

        // 팔레트 모양 저장 (EASYDECK_SELFTEST_PNG 를 주면)
        PaletteController.shared.show()
        if let path = ProcessInfo.processInfo.environment["EASYDECK_SELFTEST_PNG"],
           let v = NSApp.windows.first(where: { $0.isVisible && $0 !== DeckController.shared.panel && $0.frame.height > 300 })?.contentView,
           let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
        try? fm.removeItem(at: tmp)
        print(fails == 0 ? "모두 통과" : "실패 \(fails)개")
        exit(fails == 0 ? 0 : 1)
    }
}
