.pragma library

// Keep the room's lock and the list of owned rooms intact. This check is
// only about the local join prompt. The server decides whether to admit us.
function requiresAdmission(room, account) {
    return !!room?.locked && account?.lobbyAdmin !== true && !account?.owned?.includes(room.id)
}
