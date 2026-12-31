import QtQuick
import QtQuick.Controls
import QtTest
import "../../ui/client"
Item {
    id: layout
    width: 900; height: 680
    QtObject {
        id: dir
        property int interfaceScale: 1
        property bool microphone: true
        property bool deafened: false
        property bool canViewCameras: true
        property bool sharing: false
        property bool reduceMotion: false
        property string nickname: "Me"
        property var participants: []
        property var participantVolumes: ({})
        property var workspace: ({owner:true,canManageRoom:true,visitors:[]})
    }
    RoomPeople {
        id: users
        width:320; height:660
        directory: dir
        colors: ({panel:"#151919",foreground:"white",accent:"#0a7fe0",focusRing:"cyan",outline:"grey",muted:"#eeeeee",warning:"orange",buttonHover:"#dddddd",accentText:"white",danger:"#ff5555",accentHover:"#ff5555",raised:"#232425"})
    }
    BoardFloatFrame {
        id: frame
        initialRect: Qt.rect(420, 120, 330, 290)
        minimumSize: Qt.size(200, 150)
        dragSurface: bar
        content: [
            Item {id: bar; width:270; height:35},
            Button {id: closeWindow; width:40; height:35; x:276; text:"X"; property int clicks:0; onClicked:++clicks}
        ]
    }
    TestCase {
        name: "MemberTransitions"; when: windowShown
        function fixture(offset, n) {
            let peers = []
            for(let i=offset; i<offset+n; ++i) peers.push({id:"id"+i,name:"test",microphone:(i%3)==0,screen:true})
            return peers
        }
        function test_roster() {
            const members = findChild(users,"callMemberRows")
            verify(!!members)
            // A displacement may begin before an arriving row finishes its fade.
            dir.participants = fixture(0,3)
            tryCompare(members,"count",3)
            wait(160)
            dir.participants = fixture(1,3)
            wait(32)
            dir.participants = fixture(2,3)
            wait(280)
            compare(members.count,3)
            compare(members.itemAtIndex(1).modelData.id,"id3")
            for (let i=0; i<members.count; ++i) {
                compare(members.itemAtIndex(i).opacity,1)
                verify(members.itemAtIndex(i).enabled)
            }
            dir.participants=[]
            wait(200)
            compare(members.count,0)
            dir.reduceMotion=true
            dir.participants = fixture(0,4)
            wait(30)
            tryVerify(()=>!!members.itemAtIndex(1))
            verify(members.itemAtIndex(1).enabled)
            compare(members.itemAtIndex(1).opacity,1)
        }
        function test_drag_chat() {
            frame.wantedRect=frame.initialRect
            mouseClick(layout,716,137)
            compare(closeWindow.clicks,1)
            mouseDrag(layout,520,170,45,65)
            compare(frame.fittedRect,frame.initialRect)
            mouseDrag(layout,520,138,45,65)
            compare(frame.fittedRect,Qt.rect(465,185,330,290))
            mouseDrag(layout,467,189,40,40)
            compare(frame.fittedRect,Qt.rect(505,225,290,250))
        }
    }
}
