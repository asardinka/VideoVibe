import QtQuick
import QtTest
import "../../examples"

Item {
    RoomAccess { id: demo }

    TestCase {
        name: "RoomAccess"
        when: windowShown

        function cleanup() {
            demo.profile.close()
            demo.role = 0
        }

        function test_prompt_data() {
            return [
                { tag: "participant", role: 0, studio: true, team: true },
                { tag: "owner", role: 1, studio: false, team: true },
                { tag: "administrator", role: 2, studio: false, team: false }
            ]
        }
        function test_prompt(row) {
            demo.role = row.role
            compare(demo.needsCode(0), row.studio)
            compare(demo.needsCode(1), row.team)
            verify(!demo.needsCode(2))
            verify(demo.rooms[0].locked && demo.rooms[1].locked)
        }
        function test_admin_is_not_owner() {
            demo.role = 2
            demo.profile.open()
            tryCompare(demo.profile, "opened", true)
            verify(demo.profile.lobbyAdmin)
            compare(demo.profile.profile.owned.length, 0)
            verify(findChild(demo.profile.contentItem, "lobbyAdminRole").visible)
            verify(!findChild(demo.profile.contentItem, "chooseLobby").visible)
            demo.role = 0
            tryCompare(demo.profile, "visible", false)
            verify(!demo.profile.lobbyAdmin)
            verify(demo.needsCode(0))
        }
    }
}
