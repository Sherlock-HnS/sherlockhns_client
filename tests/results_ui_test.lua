-- Standalone Lua test, from the repository root. VGUI is mocked, no live server needed.
local width,height,now,state=1920,1080,100,3
TEAM_HIDERS,TEAM_KILLERS=1,2
ROUND_WAITING,ROUND_END=1,4
TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER,TEXT_ALIGN_RIGHT,TOP=0,1,2,1
local hooks,receivers,panels,fonts,texts,paths={},{},{},{},{},{}
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
function math.Round(n) return math.floor(n+.5) end
function math.Clamp(n,a,b) return math.max(a,math.min(b,n)) end
function ScrW() return width end
function ScrH() return height end
function CurTime() return now end
function RealTime() return now end
function GetGlobalInt() return state end
function IsValid(p) return p and not p.removed end
function Material(path) paths[path]=true;return {path=path,IsError=function() return path:find('missing')~=nil end} end
hook={Add=function(e,id,f) hooks[id]=f end}
timer={Simple=function(_,f) f() end}
util={NetworkStringToID=function() return 1 end}
local queue,index,requests={},0,0
local function Read() index=index+1;return queue[index] end
net={Receive=function(id,f) receivers[id]=f end,ReadUInt=Read,ReadFloat=Read,ReadString=Read,
 Start=function() end,SendToServer=function() requests=requests+1 end}
local methods={}
for _,name in ipairs({'SetTitle','ShowCloseButton','SetDraggable','SetSizable','MakePopup','SetKeyboardInputEnabled',
 'SetMouseInputEnabled','SetSkin','SetTextColor','SetWrap','SetHideButtons','SetFont','SetAlpha'}) do methods[name]=function() end end
function methods:SetPos(x,y) self.x=x;self.y=y end
function methods:SetSize(w,h) self.w=w;self.h=h end
function methods:SetTall(h) self.h=h end
function methods:GetWide() return self.w end
function methods:GetTall() return self.h end
function methods:GetVBar() return self end
function methods:SetSteamID(id) self.steamid=id end
function methods:SetVisible(v) self.visible=v end
function methods:SetText(t) self.text=t end
function methods:IsHovered() return false end
function methods:Dock() self.docked=true end
function methods:DockMargin(l,t,r,b) self.right=r;self.bottom=b end
function methods:Remove() self.removed=true end
vgui={Create=function(class,parent)
 local p=setmetatable({class=class,parent=parent,children={},w=100,h=100,x=0,y=0,visible=true},{__index=methods})
 if parent then parent.children[#parent.children+1]=p end
 panels[#panels+1]=p;return p
end}
local currentFont
surface={SetFont=function(f) currentFont=f end,GetTextSize=function(t) return #t*fonts[currentFont]*.53,fonts[currentFont] end}
for _,name in ipairs({'SetDrawColor','DrawRect','DrawOutlinedRect','DrawPoly','DrawLine','SetMaterial','DrawTexturedRect'}) do surface[name]=function() end end
draw={NoTexture=function() end,RoundedBox=function() end,SimpleText=function(t,f,x,y,c,align)
 texts[#texts+1]={text=t,font=f,x=x,y=y,align=align}
end}
SherlockHNS={UI={Window=function() end,Fit=function(t) return t end,
 Colors={text=Color(236,236,240),muted=Color(160,160,170),runner=Color(96,170,240),killer=Color(226,76,68),
  overlay=Color(8,8,10,225),surface=Color(30,30,35),border=Color(62,62,70),raised=Color(42,42,48)},
 DisplayFamily=function() return 'VCR OSD Mono' end,R=function() return 6 end,
 DrawBox=function() end,DrawPanel=function() end,FontPixels=function(size)
 local f='font'..size;fonts[f]=size;return f
end}}
dofile('addon/lua/sherlockhns_client/cl_results.lua')
local function Receive(id,winner)
 queue={id,winner,90,115,2,'Ana','76561198000000001','Bruno','76561198000000002',
  2,'Killer A','76561198000000003',3,'scp_096','SCP 096','Killer B','76561198000000004',1,'missing_pill','Missing pill'}
 index=0;receivers.sherlockhns_results()
end
local function Root() for i=#panels,1,-1 do if panels[i].class=='DFrame' then return panels[i] end end end
local function Paint(p)
 if p.visible==false then return end
 if p.Paint then p:Paint(p.w,p.h) end
 local dockY=0
 for _,c in ipairs(p.children) do
  if c.docked then c.x=0;c.y=dockY;c.w=p.w-(c.right or 0);dockY=dockY+c.h+(c.bottom or 0) end
  Paint(c)
 end
end
local function Has(t) for _,r in ipairs(texts) do if r.text==t then return true end end return false end
Receive(1,TEAM_HIDERS);hooks.SherlockHNS_ResultWindow()
assert(not Root(),'network result must wait for replicated round end state')
state=ROUND_END;hooks.SherlockHNS_ResultWindow();local root=Root();Paint(root)
assert(Has('Ana') and Has('Bruno') and not Has('Killer A'),'survivor result must show only survivor rows')
assert(Has('VENCERAM') and Has('SOBREVIVEU'))
assert(root.w==width and root.h==height)
width,height=1024,768;root:Think();texts={};Paint(root)
assert(root.w==1024 and root.h==768 and Has('SOBREVIVENTES'),'compact layout must resize')
width,height=1920,1080;root:Think();texts={};Paint(root)
assert(Has('A RESISTÊNCIA PREVALECEU'),'desktop hero must restore after compact mode')
for _,p in ipairs(panels) do if p.class=='DButton' and p.parent==root then p.DoClick() end end
assert(root.removed);hooks.SherlockHNS_ResultWindow();assert(Root()==root,'dismissed result must not reopen')
Receive(2,TEAM_KILLERS);hooks.SherlockHNS_ResultWindow();root=Root();texts={};Paint(root)
assert(Has('Killer A') and Has('Killer B') and not Has('Ana'),'multiple killers must have separate cards')
assert(Has('03') and Has('01') and Has('01:30') and Has('ELIMINAÇÕES'))
assert(paths['pills/scp_096.png'] and paths['pills/missing_pill.png'],'icons must use Pills tab paths')
local visibleAvatars,hiddenAvatars=0,0
for _,card in ipairs(root.children[2].children[1].children) do
 for _,a in ipairs(card.children) do if a.class=='AvatarImage' then
  if a.visible then visibleAvatars=visibleAvatars+1 else hiddenAvatars=hiddenAvatars+1 end
 end end
end
assert(visibleAvatars==1 and hiddenAvatars==1,'missing pill must fall back without covering valid pill icons')
now=115;root:Think();assert(root.removed,'expired results must close')
hooks.SherlockHNS_RequestResults();assert(requests==1)
now=200;Receive(3,TEAM_HIDERS);hooks.SherlockHNS_ResultWindow();assert(Root()==root,'stale results must not open')
now=100;Receive(4,TEAM_HIDERS);hooks.SherlockHNS_ResultWindow();root=Root()
state=ROUND_WAITING;root:Think();assert(root.removed,'changing round must close the result')
print('PASS: deferred opening, winners, multiple killers, pill fallback, resizing, dismissal, expiry and late join request')
