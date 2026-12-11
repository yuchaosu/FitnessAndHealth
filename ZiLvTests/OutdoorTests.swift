import XCTest
@testable import ZiLv

final class GeoMathTests: XCTestCase {
    func testDistance() {
        // 北京天安门 → 故宫午门约 1.0 公里内；赤道 1 度经度约 111.2 公里
        let d = GeoMath.distance(GeoPoint(lat: 0, lon: 0), GeoPoint(lat: 0, lon: 1))
        XCTAssertEqual(d, 111_195, accuracy: 100)
    }

    func testElevationHysteresis() {
        // 抖动 ±1 米不计入；真正的爬升 100 米、下降 50 米
        var eles: [Double] = []
        for i in 0...100 { eles.append(Double(i) + (i % 2 == 0 ? 1 : -1)) }
        for i in 0...50 { eles.append(100 - Double(i)) }
        let c = GeoMath.elevationChange(eles)
        XCTAssertEqual(c.up, 100, accuracy: 4)
        XCTAssertEqual(c.down, 50, accuracy: 4)
        XCTAssertEqual(GeoMath.elevationChange([5, 6, 5, 6, 5, 6]).up, 0)
    }

    private func line(_ n: Int, step: Double = 0.001) -> [GeoPoint] {
        (0..<n).map { GeoPoint(lat: 30, lon: 120 + Double($0) * step, ele: Double($0) * 10) }
    }

    func testExpandModes() {
        let p = line(5)
        let ob = GeoMath.expand(p, mode: .outAndBack)
        XCTAssertEqual(ob.points.count, 9)
        XCTAssertEqual(ob.turnaround, 4)
        XCTAssertEqual(ob.points.last, p.first)
        XCTAssertEqual(GeoMath.length(ob.points), 2 * GeoMath.length(p), accuracy: 0.01)
        let loop = GeoMath.expand(p, mode: .loop)
        XCTAssertEqual(loop.points.last, p.first)
        XCTAssertEqual(GeoMath.expand(p, mode: .oneWay).points, p)
        XCTAssertFalse(GeoMath.looksLikeLoop(p))
        XCTAssertTrue(GeoMath.looksLikeLoop(loop.points))
    }

    func testProjectionOnOutAndBackDoesNotJumpToReturnLeg() {
        let ob = GeoMath.expand(line(11), mode: .outAndBack)
        var t = RouteTracker(points: ob.points, turnaroundIndex: ob.turnaround)
        let total = t.total
        // 去程走到第 3 个点附近：进度约 3/20，不能被认成回程（17/20）
        _ = t.update(GeoPoint(lat: 30.00001, lon: 120.0005))
        _ = t.update(GeoPoint(lat: 30.00001, lon: 120.003))
        XCTAssertEqual(t.fraction, 0.15, accuracy: 0.02)
        // 走到折返点
        var events: [RouteTracker.Event] = []
        for k in 4...10 { events += t.update(GeoPoint(lat: 30, lon: 120 + Double(k) * 0.001)) }
        XCTAssertTrue(events.contains(.turnaround))
        XCTAssertEqual(t.fraction, 0.5, accuracy: 0.02)
        // 回程
        for k in stride(from: 9, through: 0, by: -1) { events += t.update(GeoPoint(lat: 30, lon: 120 + Double(k) * 0.001)) }
        XCTAssertTrue(events.contains(.finished))
        XCTAssertEqual(t.remaining, 0, accuracy: 35)
        XCTAssertGreaterThan(total, 1800)
    }

    func testOffRouteEvents() {
        var t = RouteTracker(points: line(10))
        XCTAssertEqual(t.update(GeoPoint(lat: 30, lon: 120.002)), [])
        let off = t.update(GeoPoint(lat: 30.001, lon: 120.003))   // 往北约 110 米
        guard case .offRoute(let d)? = off.first else { return XCTFail("\(off)") }
        XCTAssertEqual(d, 110, accuracy: 5)
        XCTAssertTrue(t.isOffRoute)
        XCTAssertEqual(t.update(GeoPoint(lat: 30, lon: 120.004)), [.backOnRoute])
    }

    func testResampleAndEstimates() {
        let p = line(1000, step: 0.0001)
        let r = GeoMath.resample(p, maxPoints: 100)
        XCTAssertEqual(r.count, 100)
        XCTAssertEqual(r.first, p.first)
        XCTAssertEqual(r.last, p.last)
        XCTAssertEqual(GeoMath.length(r), GeoMath.length(p), accuracy: 1)
        // 10 公里、爬升 600 米：10/4.5 + 1 ≈ 3.2 小时
        XCTAssertEqual(GeoMath.estimatedHours(distanceM: 10_000, ascentM: 600), 3.22, accuracy: 0.01)
        // 70 kg 爬升 500 米约 330 千卡
        XCTAssertEqual(GeoMath.climbKcal(ascentM: 500, weightKg: 70), 328, accuracy: 5)
        XCTAssertEqual(GeoMath.paceText(metersPerSecond: 1000.0 / 360), "6'00\"")
    }
}

final class RouteImporterTests: XCTestCase {
    func testGPXTrackWithMetadata() throws {
        let gpx = """
        <?xml version="1.0"?><gpx version="1.1" creator="AllTrails" xmlns="http://www.topografix.com/GPX/1/1">
        <metadata><name>Mount Tam Loop</name></metadata>
        <wpt lat="37.92" lon="-122.59"><name>观景台</name></wpt>
        <trk><name>Mount Tam Loop</name><trkseg>
        <trkpt lat="37.9000" lon="-122.6000"><ele>100</ele><time>2026-05-01T08:00:00Z</time></trkpt>
        <trkpt lat="37.9010" lon="-122.6010"><ele>120.5</ele><time>2026-05-01T08:05:00Z</time></trkpt>
        <trkpt lat="37.9020" lon="-122.6020"><ele>140</ele></trkpt>
        </trkseg></trk></gpx>
        """
        let r = try XCTUnwrap(RouteImporter.parse(Data(gpx.utf8), ext: "gpx").first)
        XCTAssertEqual(r.name, "Mount Tam Loop")
        XCTAssertEqual(r.points.count, 3)
        XCTAssertEqual(r.points[1].ele, 120.5)
        XCTAssertNotNil(r.points[0].time)
        XCTAssertTrue(r.hasTimes)
        XCTAssertEqual(r.waypoints.first?.name, "观景台")
    }

    func testGPXRouteOnlyAndMultipleTracks() throws {
        let rte = #"<gpx><rte><name>计划路线</name><rtept lat="30" lon="120"/><rtept lat="30.01" lon="120.01"/></rte></gpx>"#
        XCTAssertEqual(try RouteImporter.parse(Data(rte.utf8), ext: "gpx").first?.points.count, 2)
        let two = #"<gpx><trk><name>A</name><trkseg><trkpt lat="30" lon="120"/><trkpt lat="30.1" lon="120"/></trkseg></trk><trk><name>B</name><trkseg><trkpt lat="31" lon="121"/><trkpt lat="31.1" lon="121"/></trkseg></trk></gpx>"#
        XCTAssertEqual(try RouteImporter.parse(Data(two.utf8), ext: "gpx").map(\.name), ["A", "B"])
    }

    func testKMLLineStringAndGxTrack() throws {
        let kml = """
        <kml xmlns="http://www.opengis.net/kml/2.2" xmlns:gx="http://www.google.com/kml/ext/2.2"><Document><name>两步路轨迹</name>
        <Placemark><name>起点</name><Point><coordinates>116.1,40.1,50</coordinates></Point></Placemark>
        <Placemark><name>线路</name><LineString><coordinates>
          116.1,40.1,50 116.2,40.2,80
          116.3,40.3,120
        </coordinates></LineString></Placemark>
        <Placemark><gx:Track><when>2026-01-01T00:00:00Z</when><when>2026-01-01T00:01:00Z</when>
        <gx:coord>116.1 40.1 50</gx:coord><gx:coord>116.2 40.2 60</gx:coord></gx:Track></Placemark>
        </Document></kml>
        """
        let rs = try RouteImporter.parse(Data(kml.utf8), ext: "kml")
        XCTAssertEqual(rs.count, 2)
        XCTAssertEqual(rs[0].name, "线路")
        XCTAssertEqual(rs[0].points.map(\.lat), [40.1, 40.2, 40.3])
        XCTAssertEqual(rs[0].points[2].ele, 120)
        XCTAssertEqual(rs[0].waypoints.first?.name, "起点")
        XCTAssertTrue(rs[1].hasTimes)
        XCTAssertEqual(rs[1].name, "两步路轨迹", "没有名称的轨迹用文档名")
    }

    func testKMZDeflated() throws {
        let data = try XCTUnwrap(Data(base64Encoded: "UEsDBBQAAAAIAABui10DimKsBgAAADIAAAAMAAAAaW1hZ2VzL2EucG5nq6ggFQAAUEsDBBQAAAAIAABui10tDE+cyAAAACkBAAAHAAAAZG9jLmttbE3PTw7BQBQG8KtI1828mfoTI8/YWFpInKCpCRP6RtqhTmHvArZiRVi4DMEtFE11+8v38r0Pe+t4XlvpJDWWup5g3OspnOWWO6Vdb+rcogOQZRmzC00TkzLSDvIEBCzwFPZttIw1OYUUxlq9dtv74fDY7B/nK8KXcDgPIx2HyazI3E6X57EaGBjSI5cYmiiMrE3GhkKnUyVEi4l2m/t1yaQMuC84r/1QFljPsVmg5AU2uB+UyfJc+EJwhGoBQrUaKo/Cf9dnrHoDUEsBAhQDFAAAAAgAAG6LXQOKYqwGAAAAMgAAAAwAAAAAAAAAAAAAAIABAAAAAGltYWdlcy9hLnBuZ1BLAQIUAxQAAAAIAABui10tDE+cyAAAACkBAAAHAAAAAAAAAAAAAACAATAAAABkb2Mua21sUEsFBgAAAAACAAIAbwAAAB0BAAAAAA=="))
        let r = try XCTUnwrap(RouteImporter.parse(data, ext: "kmz").first)
        XCTAssertEqual(r.name, "主路线")
        XCTAssertEqual(r.points.count, 4)
        XCTAssertEqual(r.points[2].ele, 200)
        // 扩展名不对时按内容识别
        XCTAssertEqual(try RouteImporter.parse(data, ext: "zip").first?.points.count, 4)
    }

    func testTCX() throws {
        let tcx = """
        <TrainingCenterDatabase><Activities><Activity Sport="Running"><Id>2026-03-01T07:00:00Z</Id><Lap><Track>
        <Trackpoint><Time>2026-03-01T07:00:00Z</Time><Position><LatitudeDegrees>31.2</LatitudeDegrees><LongitudeDegrees>121.4</LongitudeDegrees></Position><AltitudeMeters>5</AltitudeMeters></Trackpoint>
        <Trackpoint><Time>2026-03-01T07:00:10Z</Time><HeartRateBpm><Value>120</Value></HeartRateBpm></Trackpoint>
        <Trackpoint><Time>2026-03-01T07:00:20Z</Time><Position><LatitudeDegrees>31.21</LatitudeDegrees><LongitudeDegrees>121.41</LongitudeDegrees></Position><AltitudeMeters>7</AltitudeMeters></Trackpoint>
        </Track></Lap></Activity></Activities></TrainingCenterDatabase>
        """
        let r = try XCTUnwrap(RouteImporter.parse(Data(tcx.utf8), ext: "tcx").first)
        XCTAssertEqual(r.points.count, 2, "没有位置的点跳过")
        XCTAssertEqual(r.points[1].ele, 7)
    }

    func testGeoJSON() throws {
        let j = #"{"type":"FeatureCollection","features":[{"type":"Feature","properties":{"name":"西湖环线"},"geometry":{"type":"LineString","coordinates":[[120.14,30.25,10],[120.15,30.26],[120.16,30.25,12]]}},{"type":"Feature","properties":{"name":"断桥"},"geometry":{"type":"Point","coordinates":[120.15,30.26]}}]}"#
        let r = try XCTUnwrap(RouteImporter.parse(Data(j.utf8), ext: "geojson").first)
        XCTAssertEqual(r.name, "西湖环线")
        XCTAssertEqual(r.points.count, 3)
        XCTAssertNil(r.points[1].ele)
        XCTAssertEqual(r.waypoints.first?.name, "断桥")
    }

    func testErrorsAndGarbage() {
        XCTAssertThrowsError(try RouteImporter.parse(Data("hello".utf8), ext: "txt"))
        XCTAssertThrowsError(try RouteImporter.parse(Data("<gpx></gpx>".utf8), ext: "gpx"))
        XCTAssertThrowsError(try RouteImporter.parse(Data([0x50, 0x4B, 0x03, 0x04, 0, 0]), ext: "kmz"))
        // 0,0 和越界坐标被过滤
        let bad = #"<gpx><trk><trkseg><trkpt lat="0" lon="0"/><trkpt lat="95" lon="10"/><trkpt lat="30" lon="120"/></trkseg></trk></gpx>"#
        XCTAssertThrowsError(try RouteImporter.parse(Data(bad.utf8), ext: "gpx"))
    }

    func testGPXRoundTrip() throws {
        let pts = [GeoPoint(lat: 30, lon: 120, ele: 10, time: Date(timeIntervalSince1970: 1_800_000_000)),
                   GeoPoint(lat: 30.01, lon: 120.01, ele: 12.5)]
        let data = GPXWriter.gpx(name: "我的 <轨迹> & 路线", points: pts)
        let r = try XCTUnwrap(RouteImporter.parse(data, ext: "gpx").first)
        XCTAssertEqual(r.name, "我的 <轨迹> & 路线")
        XCTAssertEqual(r.points.count, 2)
        XCTAssertEqual(r.points[1].ele, 12.5)
        XCTAssertEqual(r.points[0].time, pts[0].time)
    }
}
