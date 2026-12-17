import Foundation
import Testing
@testable import RouteEatsCore

struct SharedListTests {
    let fixture = """
    )]}'
    [[["ABCDEFGHIJKLmnop1234",1,null,1,1],4,[2,1,"u"],["某人","pic","1"],"測試清單","說明",null,null,[\
    [null,[null,null,"",null,"",[null,null,25.0244431,121.5313469],["3765758057321604261","-5528640316224725712"]],"泰順食堂","備註一",null],\
    [null,[null,null,"",null,"",[null,null,22.6723428,120.489828],["3777994449160716261","3110206683942252899"]],"Nomu 屏東總店","",null],\
    [null,[null,null,"",null,"",null,null],"壞資料","",null]\
    ],[],null,null,3]]
    """

    @Test func extractsListIDFromLinks() {
        #expect(SharedList.listID(from: "https://www.google.com/maps/@37.9,24.3,3z/data=!4m3!11m2!2sXq7LmN2pR4sT9vW1yZ3aBc!3e3?entry=ttu") == "Xq7LmN2pR4sT9vW1yZ3aBc")
        #expect(SharedList.listID(from: "https://www.google.com/maps/@23.7,119.3,8z/data=!4m2!11m1!2sKd5fH8jQ0nP6rU2wE4tYgA?entry=ttu") == "Kd5fH8jQ0nP6rU2wE4tYgA")
        #expect(SharedList.listID(from: "https://www.google.com/maps/placelists/list/Xq7LmN2pR4sT9vW1yZ3aBc") == "Xq7LmN2pR4sT9vW1yZ3aBc")
        #expect(SharedList.listID(from: "https://www.google.com/maps/place/A/data=!4m2!3m1!1s0x1:0x2") == nil)
        #expect(SharedList.isShortLink("https://maps.app.goo.gl/abc"))
    }

    @Test func parsesItemsWithCoordinatesAndCodes() throws {
        let r = try SharedList.parse(fixture)
        #expect(r.listID == "ABCDEFGHIJKLmnop1234")
        #expect(r.title == "測試清單")
        #expect(r.owner == "某人")
        #expect(r.total == 3)
        #expect(r.parsed.rows.count == 2)
        #expect(r.parsed.invalid == 1)
        let first = r.parsed.rows[0]
        #expect(first.name == "泰順食堂")
        #expect(first.note == "備註一")
        #expect(first.coordinate == Coordinate(latitude: 25.0244431, longitude: 121.5313469))
        // 負數的第二段要以無號整數表示
        #expect(first.placeCode == "0x3442a90054b824a5:0xb34652eca4859d30")
        #expect(Takeout.placeCode(from: first.url) == first.placeCode)
        #expect(r.parsed.rows[1].url.contains("Nomu+%E5%B1%8F"))
    }

    @Test func badResponseThrows() {
        #expect(throws: SharedListError.badResponse) { try SharedList.parse("<html>") }
    }

    @Test func syncRemovesPlacesDroppedFromRemoteList() throws {
        let list = UUID(), mine = UUID()
        var places: [Place] = []
        let r = try SharedList.parse(fixture)
        Library.merge(r.parsed, listID: list, into: &places)
        Library.merge(TakeoutParseResult(rows: [r.parsed.rows[1]]), listID: mine, into: &places)
        #expect(places.count == 2)

        var smaller = r.parsed
        smaller.rows = [r.parsed.rows[0]]
        let (_, removed) = Library.sync(smaller, listID: list, into: &places)
        #expect(removed == 1)
        #expect(places.count == 2) // Nomu 仍在我的清單
        #expect(places.first { $0.name.hasPrefix("Nomu") }?.listIDs == [mine])
    }
}
