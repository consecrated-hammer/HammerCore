-- A click just beside a cell's small button must reach the button, never the
-- switch that fills the rest of the cell.
package.path="./tests/?.lua;"..package.path
local wow=require("wow")
local function eq(a,b,label) assert(a==b,label..": "..tostring(a).." ~= "..tostring(b)) end
for _,theme in ipairs({"modern","classic"}) do
 wow.Install()
 local ns=wow.LoadHammerCore("src","Test");local HC=ns.HammerCore
 HC.Theme.registry.classic.available=true
 local saved={hammerCore={theme=theme}}
 HC:Init({name="Test",command="test",db=function()return saved end})
 local UI=HC.UI
 local panel=CreateFrame("Frame",nil,UIParent);panel.hcColumns=2;panel.hcRefresh={}
 local on=true
 local row=UI.Check(panel,"Play sound","Hint",0,function()return on end,function(v)on=v end)
 row.hcCheckbox.SetFrameLevel(row.hcCheckbox,7)
 row.hcCheckbox.GetFrameLevel=function(self)return self.frameLevel end
 local insets
 wow.methods.SetHitRectInsets=function(_,...)insets={...}end
 local test=UI.CellAction(row,"Test",52,"Play it")
 assert(insets,theme..": the button widens its click area")
 local left,right,top,bottom=unpack(insets)
 eq(test:GetHeight()-top-bottom,row:GetHeight(),theme.." click area covers the cell's full height")
 local _,over,_,gap=test:GetPoint()
 eq(over,row.hcCheckbox.track or row,theme.." button sits beside the switch")
 eq(right,gap,theme.." click area closes the gap to the switch")
 eq(left<0,true,theme.." click area reaches towards the label")
 eq(test.frameLevel,9,theme.." button is above the switch")
 -- Pressing it runs only its own action.
 local pressed=0
 test:SetScript("OnClick",function()pressed=pressed+1 end)
 test.scripts.OnClick(test)
 eq(pressed,1,"button action runs");eq(on,true,"switch is left alone")

 insets=nil
 local slider=UI.Slider(panel,"Volume",nil,0,0,100,10,function()return 50 end,function()end)
 local play=UI.CellAction(slider,"Test",52)
 local _,beside=play:GetPoint()
 eq(beside,slider.hcSlider,"button sits beside the slider")
 eq(insets,nil,"a slider keeps its own click area")
 local titled
 for _,p in ipairs(slider.Title.points)do if p[1]=="RIGHT"then titled=p[2]end end
 eq(titled,play,"the slider's label stops short of the button")
 wow.methods.SetHitRectInsets=nil
end
print("cell action tests passed")
