-- The quest journal owns the safe-area layout, scrolling and modal lifecycle.
-- Buttons send a day and an action only. Wait for the authoritative snapshot to redraw.
local Panel={}
function Panel.Render(ui,view,styles)
    local C,label,button,make,corner=styles.Colors,styles.Label,styles.Button,styles.Make,styles.Corner
    local function card(name,order,height)
        local frame=make("Frame",{Name=name,LayoutOrder=order,Size=UDim2.new(1,-8,0,height),
            BackgroundColor3=C.Panel,BorderSizePixel=0},ui.List)
        corner(frame,6)
        return frame
    end
    local function line(host,text,y,height,size,color,bold)
        local l=label(host,text,UDim2.new(1,-20,0,height),UDim2.fromOffset(10,y),size,color)
        if bold then l.Font=Enum.Font.GothamBold end
        return l
    end
    local function action(host,name,title,top,tint,enabled)
        local b=button(host,title,UDim2.new(1,-16,0,44),UDim2.fromOffset(8,top),enabled and tint or C.Bg)
        b.Name=name
        if not enabled then
            b.TextColor3=C.Muted
            b.Active=false
            b.AutoButtonColor=false
        else
            b.Activated:Connect(function()
                if ui.Callbacks.PassAction then ui.Callbacks.PassAction(name,view.Day) end
            end)
        end
    end
    local function trackCard(name,x,tint,parent)
        local t=view[name]
        local premium=name=="Premium"
        local locked=premium and view.PaidStatus~="Active"
        local host=make("Frame",{Name=name.."Track",BackgroundTransparency=1,
            Size=UDim2.new(.5,0,1,0),Position=UDim2.fromScale(x,0)},parent)
        local heading=line(host,string.upper(name),5,24,14,tint,true)
        heading.TextXAlignment=Enum.TextXAlignment.Center
        local detail=t.CheckedIn and "Daily claimed" or ("Daily +"..t.Daily.." coins")
        local amount=line(host,detail,27,36,12,C.Ink)
        amount.TextXAlignment=Enum.TextXAlignment.Center
        if locked then
            local status=view.PaidStatus
            local text=({Offline="Coming soon",Checking="Checking…",Closing="Sales closed",
                Retry="Check access",Buy="Get Premium"})[status]
            action(host,"Buy",text or "Locked",66,tint,status=="Buy" or status=="Retry")
        else
            action(host,name,t.Available>0 and ("Collect +"..t.Available) or "Collected",66,tint,t.Available>0)
        end
    end
    local summary=card("PassProgress",1,87)
    line(summary,string.format("COVE PASS  ·  TIER %d / %d",view.Tier,#view.Free.Tiers),5,24,15,C.Ink,true)
    local maxed=view.Tier==#view.Free.Tiers
    local text=maxed and "All tiers unlocked" or (view.XP%view.Step.." / "..view.Step.." XP to next tier")
    line(summary,text,28,20,12,C.Aqua)
    local rail=make("Frame",{Size=UDim2.new(1,-20,0,6),Position=UDim2.fromOffset(10,50),
        BorderSizePixel=0,BackgroundColor3=C.Bg},summary)
    make("Frame",{Size=UDim2.fromScale(maxed and 1 or (view.XP%view.Step)/view.Step,1),
        BorderSizePixel=0,BackgroundColor3=C.Aqua},rail)
    line(summary,"+5 XP per catch  ·  +20 XP on free check-in",58,26,11,C.Muted)
    local tracks=card("PassRewards",2,118)
    trackCard("Free",0,C.Aqua,tracks)
    trackCard("Premium",.5,C.Gold,tracks)

    local prize=card("CollectionFinale",view.Qualified and 0 or 4,154)
    line(prize,"TUNG TUNG SAHUR  ·  "..view.Caught.." / "..view.Total,4,28,13,C.Gold,true)
    local offline=view.PrizeStatus=="Offline"
    local description=offline and "Planned Roblox avatar prize. Complete the collection to qualify. No paid pass needed."
        or "Complete the collection for a free Roblox avatar item while supplies last. No paid pass needed."
    line(prize,description,32,64,12,C.Ink)
    local status=offline and (view.Qualified and "Qualified  ·  Coming soon" or "Coming soon")
        or view.PrizeStatus=="Owned" and "In Roblox inventory"
        or view.PrizeStatus=="Checking" and "Checking…"
        or view.Qualified and "Check free availability" or "Complete the collection"
    action(prize,"Avatar",status,100,C.Gold,view.Qualified and view.PrizeStatus=="Ready")

    local jobs=card("PassMissions",3,168)
    line(jobs,"DAILY MISSIONS",6,24,14,C.Aqua,true)
    for i,task in ipairs(view.Tasks) do
        local done=task.Progress>=task.Goal
        local l=line(jobs,task.Title,29+(i-1)*44,42,12,done and C.Aqua or C.Ink)
        l.Size=UDim2.new(1,-110,0,42)
        local meter=label(jobs,string.format("%d/%d  +%d XP",task.Progress,task.Goal,task.XP),
            UDim2.fromOffset(90,42),UDim2.new(1,-100,0,29+(i-1)*44),12,done and C.Aqua or C.Gold)
        meter.TextXAlignment=Enum.TextXAlignment.Right
    end
    local tiers=card("TierLadder",5,62+#view.Free.Tiers*34)
    local function column(text,x,w,y,color,bold)
        local l=label(tiers,text,UDim2.new(w,-4,0,32),UDim2.new(x,2,0,y),12,color)
        l.TextXAlignment=Enum.TextXAlignment.Center
        if bold then l.Font=Enum.Font.GothamBold end
    end
    column("Tier",0,.2,2,C.Muted,true)
    column("Free",.2,.4,2,C.Aqua,true)
    column("Premium",.6,.4,2,C.Gold,true)
    for i,coins in ipairs(view.Free.Tiers) do
        local y=i*34
        local tint=i<=view.Tier and C.Ink or C.Muted
        column(tostring(i),0,.2,y,tint,true)
        column(i<=view.Free.Claimed and "Collected" or coins.." coins",.2,.4,y,tint)
        column(i<=view.Premium.Claimed and "Collected" or view.Premium.Tiers[i].." coins",.6,.4,y,tint)
    end
    line(tiers,"Collect before the monthly reset.",#view.Free.Tiers*34+33,24,11,C.Muted)
end
return Panel
