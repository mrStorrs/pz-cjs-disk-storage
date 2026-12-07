dofile("42.22/media/lua/client/CJSDiskLedger.lua")
local L = CJSDiskLedger
local disk = L.create(65536 * 1000000)
local other = L.create(disk.capacity)
local tiny = {kind="Example.Contact",weight=5000,name="Contact",bulk=true}
L.add(disk,"contact",tiny,10000000)
assert(disk.used==50000000000 and next(disk.rows,"contact")==nil)
for _=1,10000 do
    assert(L.move(disk,other,"contact",10000000)==10000000)
    assert(L.move(other,disk,"contact",10000000)==10000000)
end
assert(disk.used==50000000000 and other.used==0)
local small=L.create(128*1000000)
assert(L.move(disk,small,"contact",10000000)==25600)
assert(L.move(disk,small,"contact",1)==0)
assert(L.move(small,small,"contact",1)==0)
assert(disk.rows.contact.count+small.rows.contact.count==10000000)
for n=1,5000 do L.add(other,tostring(n),tiny,1) end
assert(other.used==25000000)
print("PASS ten million units, 20,000 bulk transfers, capacity, distinct types")
for i=1,5000,2 do L.remove(other,tostring(i),1) end
assert(other.size==2500)
for i=1,other.size do assert(other.rows[other.keys[i]].index==i) end
