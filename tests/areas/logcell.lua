-- RunLogCellTests
local ns, check, frames, Frame = ...

function RunLogCellTests()
	local k, who, detail =
		ns.LogView.Cells({ kind = "level", name = "A B", from = 33, to = 34 })
	check(
		k == "Level up" and who == "A B" and detail == "33 -> 34",
		"log cells for a level-up"
	)
	k, who, detail =
		ns.LogView.Cells({ kind = "renamed", from = "Old", to = "New" })
	check(who == "Old" and detail == "now New", "log cells for a rename")
	k, who, detail = ns.LogView.Cells({ kind = "joined", name = "Z" })
	check(k == "Joined" and detail == "", "log cells for a join")
end
RunLogCellTests()
