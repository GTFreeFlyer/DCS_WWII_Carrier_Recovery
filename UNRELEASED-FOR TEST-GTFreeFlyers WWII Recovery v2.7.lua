local versionNumber = "2.6"
--[[
GTFreeFlyer's WWII Carrier Recovery Script for DCS World, created March 2026

INSTRUCTIONS:
  This script was designed so that you do not need to open it, edit it, or be reading this at all.  Lua is not for everyone, I get that. 
  I have spent a lot of time on the documentation and think you will apprecitate it.  It is very easy to set up in the mission editor.

YOUR GO-TO RESOURCE FOR ANY QUESTIONS OR TROUBLESHOOTING:
  For the full documentation with visual aids, latest version, mission briefing resources, and miz examples, and video tutorials, please visit:
  https://github.com/GTFreeFlyer/DCS_WWII_Carrier_Recovery

COPYRIGHT AND TERMS OF USE:
  All rights reserved. Copyright 2026 by GTFreeFlyer.
  This script is free to use and distribute for non-commercial use.  Lots of hard work went into this, so please give credit where credit is due if you use this script.
  It's as simple as dropping a line in your mission briefing, like "WWII Recovery script by GTFreeFlyer" or something like that.  Thanks, and enjoy, AND SHARE the script!
  No part of this script may be reproduced, distributed, or transmitted in any form or by any means, including but not limited to copying, recording, 
  or other electronic or mechanical methods, for commercial use, without the prior written permission of the author, GTFreeFlyer.

CONTACT INFO:
  GTFreeFlyer@yahoo.com, or GTFreeFlyer on Discord and the ED Forums.
]]
---------------------------------------------------------------------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------------------------------------------------------------------
env.info("GTFreeFlyer's WWII Recovery script v" .. versionNumber .. " loading...")
---------------------------------------------------------------------------------------------------------------------------------------------------
--WARNING! DO NOT CHANGE ANY OF THE VALUES BELOW.  THESE ARE DEFAULT VALUES.  IF YOU WANT TO CHANGE THEM, THEN YOU NEED TO CREATE A...
--...TRIGGER IN THE MISSION EDITOR. PLEASE SEE THE GITHUB DOCUMENTION, INSTALLATION STEP NUMBER 7.
--GITHUB LINK IS AT THE TOP OF THIS SCRIPT FILE.

--Variables meant to have options in the mission editor triggers for the user to tweak (optional)
local initialTZDistanceBehindCarrier = InitialTZDistanceBehindCarrier or 0 --feet, distance behind the carrier's stern where the script initialization TZ is
local initialTZDistanceStarboard = InitialTZDistanceStarboard or 950 --feet, distance to the starboard side of the carrier where the script initialization TZ is
local initialTZRadius = InitialTZRadius or 900 --feet, this in combination with the above setting leaves a smaller buffer zone to the starboard side of the carrier just in case the pilot overshoots the centerline in the final turn.

local airspaceRadius = AirspaceRadius or 10 --nautical miles, radius of the airspace around the carrier where the grading script will be active, and where the carrier will turn into the wind if there's a plane inside. Must encompass the initial TZ
local airspaceCeiling = AirspaceCeiling or 2500 --feet, ceiling of the airspace, as defined in the setting above

local scoreSummaryDisplayTime = ScoreSummaryDisplayTime or 60 --seconds, how long to display the score summary after landing, boltering, or taking off again. Set to zero to hide scoring
local otherPlayerScoreDisplayTime = OtherPlayerScoreDisplayTime or 15 --seconds, how long to display other players' one-liner score summaries to all players. Set to zero to hide scoring

local showLSOSignals = (ShowLSO == nil) and true or ShowLSO --boolean, if true, the script will display LSO signals to the player based on their performance in each flight segment. If false, no LSO signals will be shown.

local carrierAutoTurn = (CarrierAutoTurn == nil) and true or CarrierAutoTurn --boolean, if true the carrier will automatically turn into the wind when a plane enters the airspace defined above. If false, the carrier will remain on its current heading.
local randomWOD = (RandomWOD == nil) and true or RandomWOD --boolean, if true then the wind over deck will be a value between WODLow and WODHi defined below, otherwise value is equal to CarrierTargetWOD, defined below.
local WODLow = RandomWODLow or 26 --knots. This is the lower bound value for a randomly chosen wind over deck
local WODHi = RandomWODHi or 34 --knots. This is the upper bound value for a randomly chosen wind over deck.
local carrierTargetWOD = CarrierTargetWOD or 26 --knots WOD that you want the carriers to try and achieve when they automatically reposition themselves into the wind, only if RandomWOD = false
local steeringOffset = SteeringOffset or 3 --degrees. We apply an offset per historical references showing that a slight crosswind was maintained so that turbulence off the island did not interfere with the landing aircraft. A positive value indicates the ship steers to the right of the oncoming wind.
local steeringOffsetTolerance = SteeringOffsetTolerance or 2 --degrees. A random value from 0 to this number will be chosen and added or subtracted from the steeringOffset to simulate human error & precision. For example, if steeringOffset=3 and this value = 2, then each time the boat turns into the wind, the offset will be a random value  in the range of 3 deg +/- 2 deg.

local excludeGroupNames = ExcludeGroupNames or {"none"} --list of carrier group names that the script should ignore
local excludeUnitNames = ExcludeUnitNames or {"none"} --list of carrier unit names that the script should ignore. There's no need to specify a unit that is part of an excluded group in the setting above.

local fleetDetectDistance = FleetDetectDistance or 10 --nautical miles. Distance at mission start between a carrier group and another fleet group at which a carrier will be assumed to be part of the fleet
local notificationSound = NotificationSound or "notification.ogg" --sound file to play when notifying players of events such as entering the landing pattern or score summary popping up

--Local variables, hardcoded, not to be edited by the user through the mission editor
local carrierGeometry = {Essex = {length = 882.5, width = 118.1, deckHeight = 69.4, bowDistance = 469.1, starboardDistance = 55.8, centerlineDistance = -8.2}, --feet
                         FutureCarrierForExample = {length = 999, width = 999, deckHeight = 999, bowDistance = 999, starboardDistance = 999, centerlineDistance = 999 - 999 / 2},
                        } --length and width of the landing area, distance bewteen bow and starboard from the 3D model's center. Table key must be equal to unit:getTypeName() to allow easy addition of more carriers when the assets pack comes out in the future
carrierGeometry.Essex.wirePositions = {-104.057, -97.648, -91.241, -84.838, -78.439, -72.232, -67.027, -61.820, -53.420, -48.017, -40.465, -20.108, -12.567, -4.977, 2.637} --meters. Pulled from ModelViewer by Foxtrot. Index number = wire number. Values = position in 3D model (not sure what datum is)
carrierGeometry.Essex.wirePenalties = {   0.000,   0.000,   0.000,   0.000,   0.000,   0.000,   0.000,   0.000,   1.000,   2.000,   3.000,   4.000,   5.000,  6.000, 7.000} --points deducted for catching each wire, index number = wire number
local pitotInstrumentationError = {["F4U-1D"] = -1, ["F4U-1D_CW"] = -1} --The equations in this script compute CAS because intrumentation error is unknown. Use this table to define how many knots to add to CAS in order to get IAS.
--this next one is not yet in use, but will be after the Hellcat is released. It will also replace the above line, and some changes to the logic below will need to be made to put this data into the player's table
local aircraftParams = {["F4U-1D"] = {leftGearArg = 5, rightGearArg = 3, flapArg1 = 9, flapArg2 = 10, hookArg = 25, wingFoldArg = 8, pitotInstrumentationError = -1}, --gear, flaps, hook: 0 up, 1 down. Flaps in 0.2 increments. WingFold: 0 spread, 1 folded
                     ["F4U-1D_CW"] = {leftGearArg = 5, rightGearArg = 3, flapArg1 = 9, flapArg2 = 10, hookArg = 25, wingFoldArg = 8, pitotInstrumentationError = -1}, --gear, flaps, hook: 0 up, 1 down. Flaps in 0.2 increments. WingFold: 0 spread, 1 folded
                           ["F6F"] = {leftGearArg = 5, rightGearArg = 3, flapArg1 = 9, flapArg2 = 10, hookArg = 25, wingFoldArg = 8, pitotInstrumentationError = -1},
                        }
local refreshRateUpdateCarrierData = 10 --seconds
local refreshRateCheckForNewCarriers = 60 --seconds
local refreshRateCheckForNewPlayers = 1 --and update player data if there are players
local refreshRateUpdatePlayerData = 0.33 --seconds, how often to update player data when someone is inside the landing pattern
local allowableClimbRate =10 --ft/min. Deductions for altitude control only occur if your climb rate exceeds this. It's meant to take out small oscillations when holding altitude.
local allowableSpeedRate = .25 --KIAS/sec. Deductions for speed control only occur if your climb rate exceeds this. It's meant to take out small oscillations when holding altitude.
local debugMode = false --boolean, if true, will print debug info to the DCS log to help troubleshoot errors.  If false, will only print important info and score summaries.

allowableClimbRate = allowableClimbRate / 196.9 --convert to m/s
allowableClimbRate = allowableClimbRate / refreshRateUpdatePlayerData --meters per refresh cycle
allowableSpeedRate = allowableSpeedRate / refreshRateUpdatePlayerData --KIAS per refresh cycle

--Placeholders for data that will be collected. Do not edit.
local carriers = {} --contains CV objects found in mission
local players = {} --only tracks players in the landing pattern, not all players in the mission. Contains player objects
local carrierTypes = {"Essex"} --unit names of carrier types that this script will recognize as carriers and attempt to manage
local carrierGroups = {} --contains the DCS group objects for carriers found in the mission. No repeats if there are multiple carriers in a group. Key = group name, value = group object with an extra key/values appended: RouteOverride = false/true, GroupToFollow = groupObj
local fleetGroups = {} --contains ship group objects that do not have carriers that will turn into the wind. Carrier groups are assigned to follow the nearest fleet group (within defined limit) of same coalition at mission start.

--Forward-declare because of the order in which these function are defined.
local updateCarrierData
local relativeCourse
local fileName
------------------------------------------------------------------------------------------------------------------------------------------------
--Definitions of the flight segments
local flightSegments = {
    --index 1:
    {name = "INITIAL PASS:",
     initiator = 'hit the intital TZ behind the ship',
     speedIAS = {min=115, max=125}, --kts, when passing the bridge
     altitude = {min=250, max=350}, --feet, when passing the bridge
     lateralOffset = {min=750, max=1050}, --feet. USF-77 says 300 yards is appropriate. We'll leave a tolerance of 50 yards either side of that
     terminator = 'abeam bridge'
    },
    --index 2:
    {name = "UPWIND:",
     speedIAS = {min=115, max=125}, --kts, average for the whole segment
     altitude = {min=250, max=350}, --feet, average for the whole segment
     relativeCourse = {min=-3, max=3}, --degrees relative to the carrier, from the start point to the end point of the segment
     longitudinalOffset = {min=3000, max=airspaceRadius * 6000}, --feet, distance from the bow where the break turn should begin
     terminator = 'bank angle more than 20 degrees left'
     },
    --index 3:
    {name = "BREAK:", --first 90 degrees of turn (ground track, not magnetic heading)
     bankAngle = {min=-45, max=-15}, --degrees, average for the whole segment
     terminator = 'course relative to carrier -90 degrees'
    },
    --index 4:
    {name = "TURN TO DOWNWIND:", --2nd 90 degrees of turn (ground track, not magnetic heading)
     bankAngle = {min=-45, max=-15}, --degrees, average for the whole segment
     terminator = 'course relative to carrier -175 degrees'
    },
    --index 5:
    {name = "DOWNWIND:",
     speedIAS = {min=90, max=110}, --kts, average for the whole segment
     altitude = {min=100, max=200}, --feet, average for the whole segment
     lateralOffset = {min=-3600, max=-3000}, --feet. USF-77 says 1000-1200 yards is appropriate
     terminator = 'bank angle more than 20° left and leg time more than 1 second'
    },
    --index 6:
    {name = "TURN TO BASE:", --first 90 degrees of turn (ground track, not magnetic heading)
     terminator = 'course relative to carrier -270 degrees'
    },
    --index 7:
    {name = "GROOVE ENTRY:", --2nd 90 degrees of turn (ground track, not magnetic heading)
     terminator = 'course relative to carrier -355 degrees and bank angle less than 10 degrees'
    },
    --index 8:
    {name = "IN THE GROOVE:",
     longitudinalOffset = {min=-600, max=-450}, --feet, distance from the stern, for scoring the final approach. USF-77 says 150-200 yards is appropriate. Use negative numbers to indicate limits are behind the stern
     terminator = 'crossing over the stern'
    },
    --index 9:
    {name = "STERN CROSSING:",
     speedIAS = {min=70, max=90}, --kts, at the moment of crossing the stern
     altitude = {min=0, max=40}, --feet above the ship's deck
     lateralOffset = {min=-20, max=20}, --feet. Allowable left/right alignment with runway centerline
     headingDelta = {min=-5, max=5}, --degrees, difference between the player's heading and the carrier's heading
     relativeCourse = {min=-5, max=5},  --degrees relative to the carrier, at the stern crossing point.  The plane should be lined up with the carrier when crossing the stern
     terminator = 'speed less than 1 kts relative to the carrier (trap), or longitudinal offset fwd of the bow (bolter)'
    },
    --index 10:
    {name = "LANDING:",
     time = {min=0, max=10}, --seconds (you need to pull forward 30 feet to clear the deck ASAP)
     terminator = 'pull forward 30 feet from where you stopped'
    },
    --index 11:
    {name = "CLEARING DECK:",
     terminator = 'speed less than 1 kts relative to the carrier (parked), or longitudinal offset fwd of the bow (takeoff again)'
    },
    --index 12:
    {name = "PARKED:", --when this segment is detected, display the results, then remove player from player list
     terminator = 'results displayed'
    },
    --index 13:
    {name = "TAKEOFF AGAIN:", --when this segment is detected, display the results, then remove player from player list
     terminator = 'results displayed'
    },
    --index 14:
    {name = "BOLTER:", --when this segment is detected, display the results, then remove player from player list
     terminator = 'results displayed'
    },
    --index 15:
    {name = "CRASH LANDING:", --when this segment is detected, display the results, then remove player from player list
     terminator = 'results displayed'
    },
}
------------------------------------------------------------------------------------------------------------------------------------------------
--print debug info
local function printDebug(message)
    if debugMode then
        env.info("[DEBUG] " .. message)
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--randomly select a praise
local function getRandomPraise()
    local praises = {
        "Excellent!",
        "Well done!",
        "Great job!",
        "Fantastic!",
        "Outstanding!",
        "Nailed it!",
        "Perfect!",
        "Impressive!",
        "Superb!",
        "Brilliant!",
        "Magnificent!",
        "Exceptional!",
        "Remarkable!",
        "Spectacular!",
        "Incredible!",
        "Phenomenal!",
        "Extraordinary!",
        "Marvelous!",
        "Fabulous!",
        "Stupendous!",
        "Legendary!",
        "Awesome!",
        "Top-notch!",
        "Super!",
        "Splendid!",
        "Terrific!",
        "Amazing!",
        "Flawless!",
        "Genius!"
    }
    return praises[math.random(#praises)]
end
------------------------------------------------------------------------------------------------------------------------------------------------
--convert radians to degrees and normalize to 0 to 360
local function radToDeg(radians)
    return (radians * 180 / math.pi + 360) % 360
end
------------------------------------------------------------------------------------------------------------------------------------------------
--convert degrees to radians and normalize to 0 to 2*pi
local function degToRad(degrees)
    return (degrees * math.pi / 180) % (2 * math.pi)
end
------------------------------------------------------------------------------------------------------------------------------------------------
--convert m/s to kts
local function metersPerSecToKts(metersPerSec)
    return metersPerSec * 1.94384
end
------------------------------------------------------------------------------------------------------------------------------------------------
--rotate a vec3 point around another vec3 point by a given heaing in degrees.  Ignores the y component
local function rotatePoint(point, center, angle)
    --printDebug(string.format("Rotating point (%.2f, %.2f, %.2f) around center (%.2f, %.2f, %.2f) by angle %.2f degrees", point.x, point.y, point.z, center.x, center.y, center.z, angle))
    local translatedX = point.x - center.x
    local translatedZ = point.z - center.z

    local rotatedX =  translatedX * math.cos(degToRad(angle)) - translatedZ * math.sin(degToRad(angle))
    local rotatedZ =  translatedX * math.sin(degToRad(angle)) + translatedZ * math.cos(degToRad(angle))
    --printDebug(string.format("deg2Rad(angle) = %.2f radians", degToRad(angle)))
    --printDebug(string.format("After rotation, intermediate rotatedX: %.2f", rotatedX))
    --printDebug(string.format("After rotation, intermediate rotatedZ: %.2f", rotatedZ))

    rotatedX = rotatedX + center.x
    rotatedZ = rotatedZ + center.z
    return {x = rotatedX, y = point.y, z = rotatedZ}
end
------------------------------------------------------------------------------------------------------------------------------------------------
--calculate the average of a table of numbers
local function calculateAverage(tbl)
    if #tbl == 0 then return 0 end --avoid division by zero
    local sum = 0
    for idx, val in ipairs(tbl) do
        sum = sum + val
    end
    return sum / #tbl
end
------------------------------------------------------------------------------------------------------------------------------------------------
--calculate altitude AGL for a given object
local function getAltitudeAGLft(unitObj)
	local pos = unitObj:getPosition().p
	local playerPos = {
	   x = pos["x"],
	   y = pos["y"],
	   z = pos["z"]
	}
	local TerrainPos = land.getHeight({x = playerPos.x, y = playerPos.z}) --function uses a Vec2, so playerPos x and z are mapped to getHeight x and y
	local playerAgl = (playerPos.y - TerrainPos) * 3.28084 --convert meters to feet
	return playerAgl
end
------------------------------------------------------------------------------------------------------------------------------------------------
--calculate distance between two points, return meters
local function calculateDistance2D(point1, point2) --takes in two vec3's
    local dx = point2.x - point1.x
    local dz = point2.z - point1.z
    return math.sqrt(dx^2 + dz^2)
end
------------------------------------------------------------------------------------------------------------------------------------------------
--calculate bearing between two points, return degrees from north (0-360)
local function calculateTrueBearing(fromPoint, toPoint) --takes in two vec3's
    local dx = toPoint.x - fromPoint.x
    local dz = toPoint.z - fromPoint.z
    return radToDeg(math.atan2(dz,dx)) --degrees
end
------------------------------------------------------------------------------------------------------------------------------------------------
--calculate difference between two headings, return degrees (-180 to 180)
--negative value indicates that hdg2 is to the left of hdg1
local function headingDelta(fromHdg1, toHdg2)
    local delta = (toHdg2 - fromHdg1 + 360) % 360
    if delta > 180 then
        delta = delta - 360
    end
    return delta
end
------------------------------------------------------------------------------------------------------------------------------------------------
--display a picture on screen for a given unit
--NOTE: Don't change anything in here, so that this function can be copied to other scripts.  Change settings as need in the showLSO() function below.
function outPictureForUnit(unitID, fileName, displayTime, clearview, startDelay, hAlign, vAlign, size, sizeUnits, pictureEffect)
--REQUIRED: unitID (number), fileName (string), displayTime (integer in seconds)
--OPTIONAL: clearview (boolean, i.e. true or false). Default false. If true, picture will replace existing picture. If false, picture will be displayed on top of existing picture
--OPTIONAL: startDelay (number in seconds). Default: 0
--OPTIONAL: hAlign (number, 0=left, 1=center, 2=right). Default: center
--OPTIONAL:vAlign (number, 0=top, 1=center, 2=bottom). Default: center
--OPTIONAL: size (number, (0-100 percent)). Default: 100
--OPTIONAL: sizeUnits (number, 0 for % of original size, 1 for % of window size). Default: 0
--OPTIONAL: pictureEffect (number, 0 for picture has a fade-in, 255 for picture appears instantly). Default: 0
--NOTE: if an optional arg is skipped, you must type nil in its place, unless there are no custom settings that follow it

--example call: outPictureForUnit(Unit.getByName("Corsair 1-1"):getID(), "Picture1.jpg", 10, false, nil, 1)
--example scheduled call: timer.scheduleFunction(function() outPictureForUnit(Unit.getByName("Corsair 1-1"):getID(), "Picture1.jpg", 10, false, nil, 1) end, {}, timer.getTime() + 0.5)

--[[
to unit
    "a_out_picture_u(30, file path, 10, false, 0, \"1\", \"1\", 100, \"0\", 255)"

coalition red
	"a_out_picture_s(\"red\", file path, 10, false, 0, \"1\", \"1\", 100, \"0\", 255)"

country turkey
	"a_out_picture_c(3, file path, 10, false, 0, \"1\", \"1\", 100, \"0\", 255)"

to all
	"a_out_picture(file path, 10, false, 0, \"1\", \"1\", 100, \"0\", 255)"

picture stop
    "a_out_picture_stop()"
]]

    local fullPath = "l10n/DEFAULT/" .. fileName
    local clearView = tostring(false) --default is false
    if clearview then clearView = tostring(true) end
    local startDelay = startDelay or 0
    local hAlign = hAlign or 1
    local vAlign = vAlign or 1
    local size = size or 100
    local sizeUnits = sizeUnits or 0
    local pictureEffect = pictureEffect or 0

    --printDebug(string.format("clearView: %s, startDelay: %d, hAlign: %d, vAlign: %d, size: %d, sizeUnits: %d", clearView, startDelay, hAlign, vAlign, size, sizeUnits, pictureEffect))

    local cmdString = string.format(
        'a_out_picture_u(%d, "%s", %d, %s, %d, "%d", "%d", %d, "%d", %d)',
        unitID, fullPath, displayTime,
        clearView, startDelay,
        hAlign, vAlign,
        size, sizeUnits,
        pictureEffect
    )
    net.dostring_in('mission', cmdString)
end
------------------------------------------------------------------------------------------------------------------------------------------------
--Calculate the longitudinal and lateral offset from the carrier's centerline for a given player
local function computeOffsets(player, assignedCarrier)

    --calculate the offsets
    if assignedCarrier then
        --printDebug(string.format("Computing offsets for %s relative to carrier %s", player.Name, assignedCarrier.UnitName))
        local distanceToCarrier = calculateDistance2D(player.Unit:getPoint(), assignedCarrier.Unit:getPoint()) --meters
        --printDebug(string.format("Distance from %s to %s: %.2f feet", player.Name, assignedCarrier.Unit:getName(), distanceToCarrier * 3.28084))
        local bearingToCarrier = calculateTrueBearing(player.Unit:getPoint(), assignedCarrier.Unit:getPoint()) --true bearing from north in degrees
        --printDebug(string.format("Bearing from %s to %s: %.2f degrees", player.Name, assignedCarrier.Unit:getName(), bearingToCarrier))
        local angleDifference = (bearingToCarrier - assignedCarrier.TrueCourse + 360) % 360 --degrees True, normalized to 0-360
        if angleDifference > 180 then
            angleDifference = angleDifference - 360 --convert to -180 to 180 range
        end
        --printDebug(string.format("Angle difference between %s's bearing to %s and %s's true course: %.2f degrees", player.Name, assignedCarrier.Unit:getName(), assignedCarrier.Unit:getName(), angleDifference))
        local longitudinalOffset = distanceToCarrier * math.cos(math.rad(angleDifference)) * -3.28084 --convert meters to feet, positive is forward of the ship's center
        local lateralOffset = distanceToCarrier * math.sin(math.rad(angleDifference)) * -3.28084 --convert meters to feet, positive is right of centerline, negative is left of centerline
        --printDebug(string.format("%s: longitudinal offset: %.2f ft, lateral offset: %.2f ft", player.Name, longitudinalOffset, lateralOffset))
        return longitudinalOffset, lateralOffset --units in feet
    else
        env.info(string.format("Error: %s not found for %s when computing offsets", player.CarrierAssigned, player.Name))
        return 0, 0 --prevent nil errors
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--Similiar to above, but calculates the offset of groupA from groupB
local function computeGroupOffsets(carrierGroupObj, fleetGroupObj)

    --calculate the offsets
    if carrierGroupObj:getUnit(1) and fleetGroupObj:getUnit(1) then
        local carrierUnitObj = carrierGroupObj:getUnit(1)
        local fleetUnitObj = fleetGroupObj:getUnit(1)

        local distanceBetweenGroups = calculateDistance2D(carrierUnitObj:getPoint(), fleetUnitObj:getPoint()) --meters
        local bearingToFleet = calculateTrueBearing(carrierUnitObj:getPoint(), fleetUnitObj:getPoint()) --true bearing from north in degrees
        local fleetTrueHeading = radToDeg(mist.getHeading(fleetUnitObj, true)) --degrees from north
        --printDebug(string.format("Distance from carrier group %s to fleet group %s: %.2f feet", carrierGroupObj:getName(), fleetGroupObj:getName(), distanceBetweenGroups * 3.28084))
        --printDebug(string.format("True bearing from carrier group %s to fleet group %s: %.2f degrees", carrierGroupObj:getName(), fleetGroupObj:getName(), bearingToFleet))
        --printDebug(string.format("Fleet group %s true heading: %.2f degrees", fleetGroupObj:getName(), fleetTrueHeading))

        local angleDifference = (bearingToFleet - fleetTrueHeading + 360) % 360 --degrees True, normalized to 0-360
        --printDebug(string.format("Angle difference between carrier group %s's bearing to fleet group = %.2f", carrierGroupObj:getName(), angleDifference))

        if angleDifference > 180 then
            angleDifference = angleDifference - 360 --convert to -180 to 180 range
        end

        local longitudinalOffset = distanceBetweenGroups * math.cos(math.rad(angleDifference)) * -3.28084 --convert meters to feet, positive is forward of the ship's center
        local lateralOffset = distanceBetweenGroups * math.sin(math.rad(angleDifference)) * -3.28084 --convert meters to feet, positive is right of centerline, negative is left of centerline
        --printDebug(string.format("Carrier group %s longitudinal offset from fleet group %s: %.2f ft, lateral offset from fleet group %s: %.2f ft", carrierGroupObj:getName(), fleetGroupObj:getName(), longitudinalOffset, fleetGroupObj:getName(), lateralOffset))

        return longitudinalOffset, lateralOffset --units in feet
    else
        env.info(string.format("Error in WWII Carrier Recovery script's computeGroupOffsets() function"))
        return 0, 0 --prevent nil errors
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
-- --Calculate kts CAS
local function computeIAS(player)

    --Ground velocity vector (m/s)
    local velVector = player.Unit:getVelocity()

    --Wind velocity vector (m/s)
    local windVector = atmosphere.getWindWithTurbulence(player.CurrentPosition)

    --Air-relative velocity vector
    local rel = {
        x = velVector.x - windVector.x,
        y = velVector.y - windVector.y,
        z = velVector.z - windVector.z
    }

    --True airspeed (m/s)
    local TAS = math.sqrt(rel.x^2 + rel.y^2 + rel.z^2)

    --Atmospheric properties at altitude
    local T, P = atmosphere.getTemperatureAndPressure(player.CurrentPosition) --Kelvin, Pascals

    --Air density from ideal gas law
    local R = 287.05
    local rho = P / (R * T) --air density at altitude (kg/m^3)

    --Dynamic pressure (Pascals)
    local q = 0.5 * rho * TAS^2

    --Calibrated airspeed
    local CAS = metersPerSecToKts(math.sqrt(2 * q / 1.225)) --kts

    local IAS = CAS + player.InstrumentationError
    --printDebug(string.format("Indicated airspeed for %s: %.2f kts", player.Name, IAS))

    return IAS
end
------------------------------------------------------------------------------------------------------------------------------------------------
--CV class to store data for each carrier in the mission
local CV = {
    Unit = {},
    UnitName = '', --this will store the unit name as defined in the mission editor
    GroupName = '', --this will store the group name as defined in the mission editor
    groupObj = {}, --DCS group object for the carrier
    TypeName = '', --string. "Essex", etc.
    CurrentPosition = {}, --vec3
    PreviousPosition = {x=0, y=0, z=0}, --vec3, stores the player's previous position
    MagneticCourse = 0, --degrees from north
    MagneticHeading = 0, --degrees from north
    TrueCourse = 0, --degrees from north
    TrueHeading = 0, --degrees from north
    Speed = 0, --m/s
    LocalWindSpeed = 0, --m/s, global windspeed at the carrier's position, updated periodically
    LocalWindDirectionFrom = 0, --degrees from north, global wind direction at the carrier's position, updated periodically
    WOD = 0, --the component blowing straight down the deck (bow to stern) is positive
    CrosswindComponent = 0, --the component blowing in the starboard direction is positive
    InitialTZPosition = {}, --vec3
    Geometry = {length = 0, width = 0, deckHeight = 0, bowDistance = 0, starboardDistance = 0, portDistance = 0, sternDistance = 0, centerlineDistance = 0}, --length and width of the landing area, distance bewteen bow and starboard from the 3D model's center
    PilotsInAirspace = 0, --number of active human-piloted aircraft currently in the carrier's airspace
    OriginalRoute = {}, --table storing the carrier's original route as defined in the mission editor, not changed throughtout the script
    ReorderedRoute = {}, --a copy of the above, but changes to always keeps the next waypoint at index number 1
    OriginalLongitudinalOffsetFromFleet = 0, --feet, positive is forward of the fleet's center, negative is aft of the fleet's center
    OriginalLateralOffsetFromFleet = 0 --feet, positive is to starboard of the fleet's center, negative is to port of the fleet's center
}

--CV class constructor
function CV:new(unit)
    local obj = {
        Unit = unit,
        UnitName = unit:getName(),
        GroupName = unit:getGroup():getName(),
        GroupObj = unit:getGroup(),
        TypeName = unit:getTypeName(),
        CurrentPosition = unit:getPoint(),
    }

    obj.Geometry = carrierGeometry[obj.TypeName] or {length = 0, width = 0, deckHeight = 0, bowDistance = 0, starboardDistance = 0, centerlineDistance = 0}
    obj.Geometry.portDistance = obj.Geometry.starboardDistance - obj.Geometry.width
    obj.Geometry.sternDistance = obj.Geometry.bowDistance - obj.Geometry.length

    --see if there is an assigned fleet group to follow, if so overwrite the carrier's route with the fleet's route
    if carrierGroups[obj.GroupName] and carrierGroups[obj.GroupName].GroupToFollow then
        obj.OriginalRoute = mist.getGroupRoute(carrierGroups[obj.GroupName].GroupToFollow:getName(), false)
        obj.OriginalLongitudinalOffsetFromFleet, obj.OriginalLateralOffsetFromFleet = computeGroupOffsets(obj.GroupObj, carrierGroups[obj.GroupName].GroupToFollow)
        printDebug(string.format("Carrier %s is following fleet group %s, copying its route", obj.UnitName, carrierGroups[obj.GroupName].GroupToFollow:getName()))
        printDebug(string.format("Carrier %s original longitudinal offset from fleet: %.2f ft, original lateral offset from fleet: %.2f ft", obj.UnitName, obj.OriginalLongitudinalOffsetFromFleet, obj.OriginalLateralOffsetFromFleet))
    else
        obj.OriginalRoute = mist.getGroupRoute(obj.GroupName, false)
        printDebug(string.format("Carrier %s is not following a fleet group, using its own route", obj.UnitName))
    end
    obj.ReorderedRoute = mist.utils.deepCopy(obj.OriginalRoute) --just make a copy of the original route to start with

    setmetatable(obj, { __index = CV })
    return obj
end
-------------------------------------------------------------------------------------------------------------------------------------------------- 
--Player class to store player data
local Player = {
	Name = '',
	Unit = {},
	UnitName = '',
	GroupName = '',
	UnitID = 0,
    Speed = 0, --m/s
    SpeedIAS = 0, --kts
    SpeedIASRecorded = {}, --table to store IAS data recorded every tick for analysis of speed control, etc.
    SpeedIASGain = 0, --kts, used to track total speed gain or loss from the start (segment 2) to finish, for scoring speed control
    PreviousSpeedIAS = 0, --kts, used to track speed changes for scoring of speed controlled
    ClimbRate = 0, --feet per minute
    InstrumentationError = 0, --kts, from the pitotInstrumentationError table defined above
    BankAngle = 0, --degrees
    BankAnglesRecorded = {}, --table to store bank angle data recorded every tick for analysis of smoothness of turns, etc.
    AltitudeAGL = 0, --feet AGL
    AltitudeAGLRecorded = {}, --table to store altitude AGL data recorded every tick for analysis of altitude control, etc.
    ElevationGain = 0, --meters. Used to track all elevation gains from start (segment 2) to finish, for scoring descent rate control
    TrueCourse = 0, --degrees
    MagneticHeading = 0, --degrees
    MagneticCourse = 0, --degrees
    TrueHeading = 0, --degrees
    LongitudinalOffset = 0, --feet, positive is forward of carrier centerline, negative is aft of carrier centerline
    LateralOffset = 0, --feet, positive is right of carrier centerline,
    TimeInCurrentSegment = 0, --seconds, updated when the player enters a new flight segment
    AircraftType = 'undefined', --string. "A-10C, "F4U-1D", etc.
    ScoreSummary = '',
    Score = 100,
    CarrierAssigned = '', --unit name of the carrier that the player is currently assigned to for landing
    CurrentPosition = {}, --vec3, updated periodically when the player is active in the script
    PreviousPosition = {x=0, y=0, z=0}, --vec3, stores the player's previous position
    PreviousPositionTime = 0, --number, stores the time when the player's previous position was recorded, for use in calculating climb rate and speed
    PositionAtStartofSegment = {}, --vec3, stores the player's position at the start of the current flight segment
    LongitudinalOffsetAtStartofSegment = 0, --feet, stores the player's longitudinal offset from the carrier at the start of the current flight segment
    TimeAtStartofSegment = 0, --seconds, stores the time when the player entered the current flight segment
    CurrentFlightSegment = 0, --index of the current flight segment in the flightSegments table that the player is currently in based on their current position and the criteria for each segment
    Pitch = 0, --degrees
    InsideInitialTZ = false, --boolean, whether the player is currently inside the initial TZ
    HasDeductionsForThisSegment = false, --boolean, used to track whether deductions have already been applied for the current segment
    LastLSOImg = '', --string, used to track the last LSO image shown for the player, to prevent repeating the same image
    ReasonForWaveoff = 'none', --string, used to track the reason for a waveoff if the player is waved off during landing, to display in the score summary
    WaveoffStartTimer = 0, --number, used to track how long the player has been in a waveoff condition
    TempCounter = 200,
    GearState = 0,
    HookState = 0,
    FlapState = 0,
    WingFoldState = 0,
}
-- Player Constructor
function Player:New(playerUnit, carrier)
	local unitName = playerUnit:getName() --string. unit name from the mission editor
	local groupName = playerUnit:getGroup():getName() --string. group name from the mission editor
	local playerName = ''
	if playerUnit:getPlayerName() then
		playerName = playerUnit:getPlayerName() --string. player name of human
	else
		playerName = playerUnit:getName() --string. player name of AI unit
	end

	local obj = {
		Name = playerName,
		Unit = playerUnit,
		UnitName = unitName,
		GroupName = groupName,
		UnitID = Unit.getID(Unit.getByName(unitName)),
        AircraftType = playerUnit:getTypeName(), --string. "A-10C, "F4U-1D", etc.
        CarrierAssigned = carrier.UnitName, --unit name of the carrier that the player is currently assigned to for landing
        CurrentPosition = playerUnit:getPoint(), --vec3, updated periodically when the player is active in the script
        MagneticHeading = radToDeg(mist.getHeading(playerUnit)), --degrees
        Pitch = radToDeg(mist.getPitch(playerUnit)), --degrees
        ScoreSummary = string.format("WWII Carrier Recovery Grading, by GTFreeFlyer\nSummary for %s, flying the %s:\n----------------------------------------------", playerName, playerUnit:getTypeName()),
	}

    for aircraftType, instrumentationError in pairs(pitotInstrumentationError) do
        if obj.AircraftType == aircraftType then
            obj.InstrumentationError = instrumentationError
            --env.info(string.format("Assigned instrumentation error of %.2f kts for %s based on aircraft type %s", instrumentationError, obj.Name, aircraftType)) --debug
            break
        end
    end 

    local speedVec = playerUnit:getVelocity() --m/s
    obj.Speed = math.sqrt(speedVec.x^2 + speedVec.y^2 + speedVec.z^2) --m/s
    obj.SpeedIAS = computeIAS(obj) --kts

	setmetatable(obj, { __index = Player })

	return obj
end
------------------------------------------------------------------------------------------------------------------------------------------------
--calculate the wind over deck (WOD) and local crosswind component at the carrier
local function calculateWOD(carrier)
    local relativeWindDirectionFrom = ((carrier.LocalWindDirectionFrom - carrier.TrueCourse + 360) % 360) --uses the ship's heading as the 0 deg heading ref. datum
    local relativeWindComponent = carrier.LocalWindSpeed * math.cos(math.rad(relativeWindDirectionFrom)) --the global windspeed component coming straight down the deck
    local relativeCrosswindComponent = carrier.LocalWindSpeed * math.sin(math.rad(relativeWindDirectionFrom)) --the component blowing in the starboard direction is positive
    carrier.WOD = relativeWindComponent + carrier.Speed
    carrier.CrosswindComponent = relativeCrosswindComponent
    local fromSide = (relativeCrosswindComponent < 0) and "from starboard" or "from port"
    --printDebug(string.format("relativeWindDirection: %.2f, relativeWindComponent: %.2f kt, WOD: %.2f kt, CrosswindComponent: %.2f kt %s", relativeWindDirectionFrom, metersPerSecToKts(relativeWindComponent), metersPerSecToKts(carrier.WOD), metersPerSecToKts(math.abs(carrier.CrosswindComponent)), fromSide))
end
------------------------------------------------------------------------------------------------------------------------------------------------
--determine if the player is inside the intial TZ of the assigned carrier
local function isInsideInitialTZ(player, assignedCarrier)
    --printDebug(string.format("Checking if %s is inside the initial TZ of carrier %s...", player.Name, assignedCarrier.UnitName))
    local distanceToInitialTZ = calculateDistance2D(player.CurrentPosition, assignedCarrier.InitialTZPosition) --meters
    if distanceToInitialTZ < (initialTZRadius * .3048) and player.CurrentPosition.y <= (airspaceCeiling * .3048) then
        return true
    else
        return false
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
local function scoreSpeed(player)
    --current logic: 1 point deduction for each 3 knots above or below the target speed range, but no deductions if between the min and max settings for the flight segment. maximum 10 points deduction
    --example: target speed 120, but 115-125 is acceptable with no deductions. If 115, then 0 deduction, if 114.9, then 5.1 point deduction
    local seg = flightSegments[player.CurrentFlightSegment]
    if not seg or not seg.speedIAS then return end --protect against nil

    local minLimit = seg.speedIAS.min
    local maxLimit = seg.speedIAS.max
    local target = (minLimit + maxLimit) / 2
    local recorded = calculateAverage(player.SpeedIASRecorded) --use the average IAS recorded during the flight segment for scoring
    local difference = math.abs(recorded - target)
    local deduction = difference / 3 --1 point deduction for each 3 knots above or below the target speed range
    if deduction > 10 then deduction = 10 end --cap the deduction at 10 points for being too fast or too slow

    if recorded >= minLimit and recorded <= maxLimit then
        env.info(string.format("%s maintained proper speed (%.2f kt)", player.Name, recorded))
    else
        player.Score = player.Score - deduction
        if player.CurrentFlightSegment == 1 or player.CurrentFlightSegment == 9 then --initial pass or stern crossing
            player.ScoreSummary = string.format("%s\n -Speed %.1f kt | Target: %d kt | -%.1f pts ", player.ScoreSummary, recorded, target, deduction)
            env.info(string.format("%s had improper speed (%.2f kt). Deduction: %.2f points", player.Name, recorded, deduction))
        else
            player.ScoreSummary = string.format("%s\n -Average speed %.1f kt | Target: %d kt | -%.1f pts ", player.ScoreSummary, recorded, target, deduction)
            env.info(string.format("%s had improper speed (%.2f kt). Deduction: %.2f points", player.Name, recorded, deduction))
        end

        player.HasDeductionsForThisSegment = true
    end

    --reset for the next segment
    player.SpeedIASRecorded = {}
end
------------------------------------------------------------------------------------------------------------------------------------------------
local function scoreAltitude(player, carrier)
    --current logic: 1 point deduction for each 10 feet above or below the target altitude, but no deductions if between the min and max settings for the flight segment. maximum 10 points deduction
    --example: target altitude 300, but 250-350 is acceptable with no deductions. If 350, then 0 deduction, if 350.1, then 5.01 point deduction
    local seg = flightSegments[player.CurrentFlightSegment]

    local minLimit, maxLimit
    local deckMin = flightSegments[player.CurrentFlightSegment].altitude.min
    local deckMax = flightSegments[player.CurrentFlightSegment].altitude.max

    if player.CurrentFlightSegment == 9 then --stern crossing
        minLimit = carrier.Geometry.deckHeight + deckMin
        maxLimit = carrier.Geometry.deckHeight + deckMax
    else
        if not seg or not seg.altitude then return end --protect against nil
        minLimit = seg.altitude.min
        maxLimit = seg.altitude.max
    end

    local target = (minLimit + maxLimit) / 2
    local recorded = calculateAverage(player.AltitudeAGLRecorded) --use the average altitude recorded during the flight segment for scoring
    local difference = math.abs(recorded - target)
    local deduction = difference / 10
    if deduction > 10 then deduction = 10 end --cap the deduction at 10 points

    if recorded >= minLimit and recorded <= maxLimit then
        env.info(string.format("%s maintained proper altitude (%.1f ft)", player.Name, recorded))
    else
        player.Score = player.Score - deduction
        if player.CurrentFlightSegment == 1 then --initial pass
            player.ScoreSummary = string.format("%s\n -Altitude %.1f ft | Target: %d ft | -%.1f pts ", player.ScoreSummary, recorded, target, deduction)
        elseif player.CurrentFlightSegment == 9 then --stern crossing
            player.ScoreSummary = string.format("%s\n -Elevation above deck %.1f ft | Target: %d ft | -%.1f pts ", player.ScoreSummary, recorded - carrier.Geometry.deckHeight, (deckMax-deckMin)/2, deduction)
        else
            player.ScoreSummary = string.format("%s\n -Average altitude %.1f ft | Target: %d ft | -%.1f pts ", player.ScoreSummary, recorded, target, deduction)
        end
        env.info(string.format("%s had improper altitude (%.2f ft). Deduction: %.2f points", player.Name, recorded, deduction))

        player.HasDeductionsForThisSegment = true
    end

    --reset for the next segment
    player.AltitudeAGLRecorded = {}
end
------------------------------------------------------------------------------------------------------------------------------------------------
local function scoreBankAngle(player)
    --current logic: 1 point deduction for each 1 deg of bank angle outside the target bank angle range, but no deductions if within the target bank angle range. maximum 10 points deduction
    local seg = flightSegments[player.CurrentFlightSegment]
    if not seg or not seg.bankAngle then return end --protect against nil

    local minLimit = seg.bankAngle.min
    local maxLimit = seg.bankAngle.max
    local target = (minLimit + maxLimit) / 2
    local recorded = calculateAverage(player.BankAnglesRecorded) --use the average bank angle recorded during the flight segment for scoring
    local difference = math.abs(recorded - target) - (maxLimit - minLimit) / 2
    local deduction = difference
    if deduction > 10 then deduction = 10 end --cap the deduction at 10 points

    if recorded >= minLimit and recorded <= maxLimit then
        env.info(string.format("%s maintained proper bank angle (%.1f deg)", player.Name, recorded))
    else
        player.Score = player.Score - deduction
        player.ScoreSummary = string.format("%s\n -Average bank angle %.1f deg | Target: %d deg | -%.1f pts ", player.ScoreSummary, math.abs(recorded), math.abs(target), deduction)
        env.info(string.format("%s had improper bank angle (%.2f deg). Deduction: %.2f points", player.Name, recorded, deduction))

        player.HasDeductionsForThisSegment = true
    end

    --reset for the next segment
    player.BankAnglesRecorded = {}
end
------------------------------------------------------------------------------------------------------------------------------------------------
local function scoreStraightCourse(player, assignedCarrier)
    --current logic: 1 point deduction for each 3 deg left or right of being parallel to ship, but no deductions if within 3 degrees, maximum 10 points deduction
    local playerCourse = calculateTrueBearing(player.PositionAtStartofSegment, player.CurrentPosition) --degrees
    local carrierCourse = assignedCarrier.TrueCourse --degrees
    --env.info(string.format("%s true course: %.2f deg, carrier true course: %.2f deg", player.Name, playerCourse, carrierCourse)) --debug
    local differenceRelativeToBoat = math.abs(headingDelta(carrierCourse, playerCourse))
    local deduction = differenceRelativeToBoat / 3
    if deduction > 10 then deduction = 10 end --cap the deduction at 10 points

    --printDebug(string.format("%s course: %.2f deg, carrier course: %.2f deg", player.Name, playerCourse, carrierCourse))
    --printDebug(string.format("%s difference in course relative to carrier: %.2f deg", player.Name, differenceRelativeToBoat))

    if differenceRelativeToBoat > flightSegments[player.CurrentFlightSegment].relativeCourse.max then
        player.Score = player.Score - deduction
        player.ScoreSummary = string.format("%s\n -Course not parallel to carrier (%.1f deg. off) | -%.1f pts ", player.ScoreSummary, differenceRelativeToBoat, deduction)
        env.info(string.format("%s course not parallel to carrier (%.2f deg off). Deduction: %.2f points", player.Name, differenceRelativeToBoat, deduction))
        player.HasDeductionsForThisSegment = true
    else
        env.info(string.format("%s course parallel to carrier within %.2f deg (%.2f deg off)", player.Name, flightSegments[player.CurrentFlightSegment].relativeCourse.max, differenceRelativeToBoat))
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--check player's course relative to the carrier's
local function getRelativeCourse(player, carrier)
    local relativeCrs = (player.TrueCourse - carrier.TrueCourse + 360) % 360 --degrees, normalized to 0-360
    return relativeCrs
end
------------------------------------------------------------------------------------------------------------------------------------------------
local function scoreLateralOffset(player, minLimit, maxLimit)
    --current logic: 1 point deduction for each 150 feet of offset outside the range, but no deductions if within the min/max range. maximum 10 points deduction
    --printDebug(string.format("scoring lateral offset... minLimit: %.2f ft, maxLimit: %.2f ft", minLimit, maxLimit))
    local target = (minLimit + maxLimit) / 2
    local recorded = player.LateralOffset --feet
    local difference = math.abs(recorded - target) - (maxLimit - minLimit)/2 --only penalize for being outside the acceptable range, not for being anywhere within the range. value will be negative if within the acceptable range

    if difference < 0 then
        env.info(string.format("%s good distance from carrier (%.1f ft)", player.Name, recorded))
    else
        local deduction = difference / 150
        if deduction > 10 then deduction = 10 end --cap the deduction at 10 points
        player.Score = player.Score - deduction
        player.ScoreSummary = string.format("%s\n -Distance from carrier %.1f yd | Target: %d yd | -%.1f pts ", player.ScoreSummary, math.abs(recorded/3), math.abs(target/3), deduction)
        env.info(string.format("%s improper distance from carrier (%.2f yd). Deduction: %.2f points", player.Name, math.abs(recorded/3), deduction))
        player.HasDeductionsForThisSegment = true
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
    local function scoreLongitudinalOffset(player, minLimit, maxLimit, assignedCarrier)
    --current logic: 1 point deduction for each 100 feet of offset outside the range, but no deductions if within the min/max range. maximum 10 points deduction
    local target = (minLimit + maxLimit) / 2

    local recorded
    if player.CurrentFlightSegment == 2 then --upwind
        recorded = player.LongitudinalOffset - assignedCarrier.Geometry.bowDistance --feet. For the initial pass, measure longitudinal offset from the bow instead of the centerline
    elseif player.CurrentFlightSegment == 8 then --in the groove
        recorded = player.LongitudinalOffsetAtStartofSegment -- this segment already include the stern offset
    else
        recorded = player.LongitudinalOffset
    end

    local difference = math.abs(recorded - target) - (maxLimit - minLimit)/2 --only penalize for being outside the acceptable range, not for being anywhere within the range. value will be negative if within the acceptable range

    if player.CurrentFlightSegment == 2 then --upwind
        if player.LongitudinalOffset >= minLimit then
            env.info(string.format("%s started break turn a good distance from bow (%.1f nm)", player.Name, math.abs(recorded/6000)))
        else
            local deduction = (1-(player.LongitudinalOffset/minLimit)) * 10 --the closer to the ship center, the higher the deduction, with a max of 100% deduction at the bow
            if deduction > 10 then deduction = 10 end --cap the deduction at 10 points
            player.Score = player.Score - deduction
            player.ScoreSummary = string.format("%s\n -Began turn too close to the bow (%.1f yds) | Min.: %.1f yds | -%.1f pts ", player.ScoreSummary, math.abs(recorded/3), math.abs((minLimit-assignedCarrier.Geometry.bowDistance)/3), deduction)
            env.info(string.format("%s too close to bow (%.1f yds). Deduction: %.2f points", player.Name, math.abs((recorded-assignedCarrier.Geometry.bowDistance)/3), deduction))
            player.HasDeductionsForThisSegment = true
        end
    elseif player.CurrentFlightSegment == 8 then --in the groove
        if difference < 0 then
            env.info(string.format("%s good groove length (%.1f yds)", player.Name, math.abs((recorded)/3)))
        else
            local deduction = difference / 100
            if deduction > 10 then deduction = 10 end --cap the deduction at 10 points
            if recorded > maxLimit then
                player.Score = player.Score - deduction
                player.ScoreSummary = string.format("%s\n -Groove too short (%.1f yds) | Target: %.1f yds | -%.1f pts ", player.ScoreSummary, math.abs(recorded/3), math.abs(target/3), deduction)
                env.info(string.format("%s groove too short (%.1f yds). Deduction: %.2f points", player.Name, math.abs(recorded/3), deduction))
                player.HasDeductionsForThisSegment = true
            elseif recorded < minLimit then
                player.Score = player.Score - deduction
                player.ScoreSummary = string.format("%s\n -Groove too long (%.1f yds) | Target: %.1f yds | -%.1f pts ", player.ScoreSummary, math.abs(recorded/3), math.abs(target/3), deduction)
                env.info(string.format("%s groove too long (%.1f yds). Deduction: %.2f points", player.Name, math.abs(recorded/3), deduction))
                player.HasDeductionsForThisSegment = true
            end
        end
    else --all other segments where longitudinal offset is scored
        if difference < 0 then
            env.info(string.format("%s started turn on time (%.1f ft)", player.Name, recorded))
        else
            local deduction = difference / 100
            if deduction > 10 then deduction = 10 end --cap the deduction at 10 points
            if recorded > maxLimit then  
                player.Score = player.Score - deduction
                player.ScoreSummary = string.format("%s\n -Started base turn too early | -%.1f pts ", player.ScoreSummary, deduction)
                env.info(string.format("%s started base turn too early. Deduction: %.2f points", player.Name, deduction))
                player.HasDeductionsForThisSegment = true
            elseif recorded < minLimit then  
                player.Score = player.Score - deduction
                player.ScoreSummary = string.format("%s\n -Started base turn too late | -%.1f pts ", player.ScoreSummary, deduction)
                env.info(string.format("%s started base turn too late. Deduction: %.2f points", player.Name, deduction))
                player.HasDeductionsForThisSegment = true
            end
        end
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
local function scoreRunwayAlignment(player, assignedCarrier) --limits are for the lateral offset
    --first, check positional alignment with the runway centerline...
    --current logic: 1 point deduction for each 5 feet off centerline, but no deductions if within the min/max range. maximum 10 points deduction
    local minLimit = assignedCarrier.Geometry.centerlineDistance + flightSegments[player.CurrentFlightSegment].lateralOffset.min
    local maxLimit = assignedCarrier.Geometry.centerlineDistance + flightSegments[player.CurrentFlightSegment].lateralOffset.max
    local target = (minLimit + maxLimit) / 2
    local recorded = player.LateralOffset
    local difference = math.abs(recorded - target)
    local deduction = difference / 5
    if deduction > 10 then deduction = 10 end --cap the deduction at 10 points

    --check course alignment with runway (+/- 5 deg okay)
    local relCrs = getRelativeCourse(player, assignedCarrier)
    env.info(string.format("%s relative course to the carrier: %.2f degrees", player.Name, relCrs))
    if (relCrs > 5 and relCrs < 90) or (relCrs > 270 and relCrs < 355) then
        if relCrs > 180 then relCrs = 360 - relCrs end --convert to the smaller angle between the two courses for scoring and feedback purposes
        player.ScoreSummary = string.format("%s\n -Course not parallel to carrier (%.1f deg off) | -3.0 pts", player.ScoreSummary, relCrs)
        player.Score = player.Score - 3
        player.HasDeductionsForThisSegment = true
    end

    --check lateral offset from centerline
    if recorded >= minLimit and recorded <= maxLimit then
        env.info(string.format("%s on centerline (%.1f ft off)", player.Name, recorded))
    else
        player.Score = player.Score - deduction
        player.ScoreSummary = string.format("%s\n -Not on centerline (%.1f ft off) | -%.1f pts ", player.ScoreSummary, recorded, deduction)
        env.info(string.format("%s not on centerline (%.2f ft off). Deduction: %.2f points", player.Name, recorded, deduction))
        player.HasDeductionsForThisSegment = true
    end

    --next, check aircraft heading alignment with the runway heading
    --current logic: 1 point deduction for each 2 degree off, but no deductions if within the min/max range. maximum 5 points deduction    
    minLimit = flightSegments[player.CurrentFlightSegment].headingDelta.min
    maxLimit = flightSegments[player.CurrentFlightSegment].headingDelta.max
    target = (minLimit + maxLimit) / 2
    local hdgDelta = headingDelta(assignedCarrier.MagneticHeading, player.MagneticHeading)
    deduction = math.abs(hdgDelta) / 2
    if deduction > 5 then deduction = 5 end --cap the deduction at 5 points

    if hdgDelta >= minLimit and hdgDelta <= maxLimit then
        env.info(string.format("%s nose aligned with runway (%.1f deg off)", player.Name, hdgDelta))
    else
        player.Score = player.Score - deduction
        local direction = '' --initialization
        if hdgDelta > 0 then
            direction = "right"
        else
            direction = "left"
        end

        player.ScoreSummary = string.format("%s\n -Nose not aligned with runway (%.1f deg to the %s) | -%.1f pts ", player.ScoreSummary, math.abs(hdgDelta), direction, deduction)
        env.info(string.format("%s nose not aligned with runway (%.2f deg off %s). Deduction: %.2f points", player.Name, math.abs(hdgDelta), direction, deduction))

        player.HasDeductionsForThisSegment = true
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--detect which wire was caught
local function detectWire(player, carrier)
    local longitudinalOffset = player.LongitudinalOffset --feet
    longitudinalOffset = longitudinalOffset * 0.3048 --convert to meters for this function
    local wire = 0 --initialize parameter
    local penalty = 0 --initialize parameter
    local approxStoppingCalibration --initialize parameter
    local wirePositions = carrier.Geometry.wirePositions
    local wirePenalties = carrier.Geometry.wirePenalties

    --We must define a calibration value because each aircraft type has different distances between its' tailhook and model center, 
    -- so where the plane comes to a stop relative to the wires will be different for each. 
    --This is a rough approximation that is tuned via flight testing   
    if carrier.TypeName == "Essex" then     
        if player.AircraftType == "F4U-1D" or player.AircraftType == "F4U-1D_CW" then
            approxStoppingCalibration = -29.033 --meters. This parameter has been tuned after flight testing in order to ensure proper wire detection.
        else
            --no other planes defined yet...
            approxStoppingCalibration = 0 --meters
        end
    else
        env.info("Error: No other carriers defined yet, so no wire calibration applied")
        approxStoppingCalibration = 0 --meters
    end

    env.info(string.format("%s longitudinal offset at stop: %.2f meters. Calibration value for %s: %.3f", player.Name, longitudinalOffset, player.AircraftType, approxStoppingCalibration))

    local lookupValue = longitudinalOffset + approxStoppingCalibration

    if lookupValue < (wirePositions[1]-5) then
        wire = -1 --signifies that the plane came to stop well before the first wire
        penalty = 10
    elseif lookupValue > (wirePositions[#wirePositions]+5) then
        wire = -99 --signifies that the plane came to stop well past the last wire
        penalty = 10
    else
        --find the value in the table that is closest to the lookupValue...
        local closestDistance = math.huge --parameter initialization
        for i, wirePosition in ipairs(wirePositions) do
            local difference = math.abs(wirePosition - lookupValue)
            if difference < closestDistance then
                closestDistance = difference
                wire = i
                penalty = wirePenalties[i]
            else
                break --exit the loop once the closest wire is found
            end
        end
    end

    if penalty > 0 then player.HasDeductionsForThisSegment = true end

    return wire, penalty

    --test results Corsair:
    --Wire Caught | Long. Offset | Speed at stern | Wire it detected |Calculated calib. value
    --      1     |   -75.85 m   |     83.73 kt   |       n/a        |       -28.207 m
    --     12     |     8.45 m   |     89.84 kt   |       12         |       -28.558 m
	--      2     |   -68.09 m   |     82.45 kt   |        2         |       -29.558 m
    --     10     |   -18.26 m   |     81.44 kt   |       10         |       -29.810 m
end
------------------------------------------------------------------------------------------------------------------------------------------------
--score descent rate control
--logic: 1 point deduction for each 50 feet of gain, max 10 points
local function scoreDescentRateControl(player)
    local elevationGainFt = player.ElevationGain / .3048
    local maxAllowed = 50 --feet    
    local deduction = 0

    if elevationGainFt > maxAllowed then
        deduction = elevationGainFt / 50
        if deduction > 10 then deduction = 10 end --cap the deduction at 10 points
        player.Score = player.Score - deduction

        local message = ''
        if deduction < 3 then
            message = "Can do better"
        elseif deduction < 7 then
            message = "Poor control"
        else
            message = "Nauseating"
        end
        player.ScoreSummary = string.format("%s\nOVERALL DESCENT RATE:\n -%s (%.1f ft elevation gain) | -%.1f pts ", player.ScoreSummary, message, elevationGainFt, deduction)
        env.info(string.format("%s descent rate control (%.2f ft gain). Deduction: %.2f points", player.Name, elevationGainFt, deduction))

        player.HasDeductionsForThisSegment = true
    else
        player.ScoreSummary = string.format("%s\nOVERALL DESCENT RATE:\n -%s", player.ScoreSummary, getRandomPraise())
        env.info(string.format("%s good descent rate control (%.2f ft gain)", player.Name, elevationGainFt))
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--score speedIAS control
--logic: 1 point deduction for each 20 knots of gain, max 10 points
local function scoreSpeedIASControl(player)
    local speedIASGain = player.SpeedIASGain
    local maxAllowed = 20 --kts    
    local deduction = 0

    if speedIASGain > maxAllowed then
        deduction = speedIASGain / 20
        if deduction > 10 then deduction = 10 end --cap the deduction at 10 points
        player.Score = player.Score - deduction

        local message = ''
        if deduction < 3 then
            message = "Can do better"
        else
            message = "Poor control"
        end
        player.ScoreSummary = string.format("%s\nOVERALL SPEED CONTROL:\n -%s (%.1f kts gain) | -%.1f pts ", player.ScoreSummary, message, speedIASGain, deduction)
        env.info(string.format("%s speed control (%.2f kts gain). Deduction: %.2f points", player.Name, speedIASGain, deduction))

        player.HasDeductionsForThisSegment = true
    else
        player.ScoreSummary = string.format("%s\nOVERALL SPEED CONTROL:\n -%s", player.ScoreSummary, getRandomPraise())
        env.info(string.format("%s good speed control (%.2f kts gain)", player.Name, speedIASGain))
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--determine grade based on final score
local function determineGrade(score)
    local grade = ''
    if score >= 98 then grade = 'A+'
    elseif score >= 93 then grade = 'A'
    elseif score >= 90 then grade = 'A-'
    elseif score >= 88 then grade = 'B+'
    elseif score >= 83 then grade = 'B'
    elseif score >= 80 then grade = 'B-'
    elseif score >= 78 then grade = 'C+'
    elseif score >= 73 then grade = 'C'
    elseif score >= 70 then grade = 'C-'
    elseif score >= 68 then grade = 'D+'
    elseif score >= 63 then grade = 'D'
    elseif score >= 60 then grade = 'D-'
    else grade = 'F'
    end
    return grade
end
------------------------------------------------------------------------------------------------------------------------------------------------
---function used to make final LSO decision
local function makeLandingDecision(player, carrier, heightAboveDeck, lateralOffset)
    if heightAboveDeck < 5 then player.ReasonForWaveoff = "Too low" return "waveoff" end
    if heightAboveDeck > 40 then player.ReasonForWaveoff = "Too high" return "waveoff" end
    if lateralOffset < -50 then player.ReasonForWaveoff = "Too far left" return "waveoff" end
    if lateralOffset > 50 then player.ReasonForWaveoff = "Too far right" return "waveoff" end
    if player.SpeedIAS > 95 then player.ReasonForWaveoff = "Too fast" return "waveoff" end
    if player.BankAngle < -30 or player.BankAngle > 30 then player.ReasonForWaveoff = "Wings not level" return "waveoff" end

    local relCourse = getRelativeCourse(player, carrier)
    relCourse = (relCourse > 180) and relCourse - 360 or relCourse --convert to a value between -180 and 180 for easier logic later.
    if relCourse > 15 or relCourse < -15 then
        player.ReasonForWaveoff = "Not flying parallel to runway"
        return "waveoff"
    end

    --check if another player is on the deck of the same assigned carrier
    local lastWirePostion = carrier.Geometry.wirePositions[#carrier.Geometry.wirePositions] * 3.28084 --feet, convert to feet for this logic
    for _, otherPlayer in ipairs(players) do
        local distanceToOtherPlayer = calculateDistance2D(player.CurrentPosition, otherPlayer.CurrentPosition) * 3.28084 --feet
        if otherPlayer ~= player and not otherPlayer.Unit:inAir() and distanceToOtherPlayer < 2000  and otherPlayer.LongitudinalOffset < lastWirePostion and otherPlayer.LateralOffset < (carrier.Geometry.starboardDistance - 15) then
            --translation: if another player is on deck, nearby, and aft of the last wire, and not within 15 feet of the starboard edge, then we must wave off
            player.ReasonForWaveoff = "Foul deck"
            return "waveoff"
        end
    end

    --if none above are true, we'll make it to this line and the landing will be a cut
    player.ReasonForWaveoff = "none"
    return "cut"
end
------------------------------------------------------------------------------------------------------------------------------------------------
--show the LSO signals to the player based on their performance in the flight segment
local function showLSO(player, carrier)

        --set the params for the outPictureForUnit function
        local fileName = "none" --will be chosen later in this function
        local displayTime = 30
        local clearView = tostring(true)
        local hAlign =  0
        local vAlign = 1
        local size = 50

    if player.LastLSOImg ~= "cut.png" and player.LastLSOImg ~= "waveoff.png" and player.LastLSOImg ~= "waveoff3.png" then
        local altitudeOffset
        local headingToAimingPoint
        local relativeCourseToCarrier = getRelativeCourse(player, carrier) --degrees
        relativeCourseToCarrier = (relativeCourseToCarrier > 180) and relativeCourseToCarrier - 360 or relativeCourseToCarrier --convert to a value between -180 and 180 for easier logic later.
        local landingDecision = "noneYet" --other valid values are "cut" or "waveoff"
        local aircraftIsDirty

        --check for configured plane
        aircraftIsDirty = false
        if player.GearState < 0.95 then --now we check for full extension
            fileName = "gear.png"
        elseif player.FlapState < 0.35 then --now we check for 30 deg minimum
            fileName = "flaps.png"
        elseif player.HookState < 0.25 then
            fileName = "hook.png"
        else
            aircraftIsDirty = true
        end

        if aircraftIsDirty == false and relativeCourseToCarrier < 10 then
            player.ReasonForWaveoff = "Gear, flaps, or hook not extended on final"
            landingDecision = "waveoff"
        end

        --printDebug(string.format("fileName: %s, player.LastLSOImg: %s, landingDecision: %s", fileName, player.LastLSOImg, landingDecision))

        if (not aircraftIsDirty) and (landingDecision ~= "waveoff") then
            if fileName ~= player.LastLSOImg then
                player.LastLSOImg = fileName --update the player's last LSO image shown so that it doesn't keep showing the same image if the player is holding a steady position
                outPictureForUnit(player.UnitID, fileName, displayTime, clearView, 0, hAlign, vAlign, size, 0, 255)
            end
            return
        end

        local onesDigit
        local tensDigit
        local steerLogic
        local headingDeltaToAimingPoint

        if aircraftIsDirty then
            --get player data needed for LSO signal logic
            local targetWire = 1
            local targetWireLocation = carrier.Geometry.wirePositions[targetWire] * 3.28084 --feet
            local heightAboveDeck = player.AltitudeAGL - carrier.Geometry.deckHeight --feet
            local lateralOffsetFromPortSide = player.LateralOffset - carrier.Geometry.portDistance --feet
            local lateralOffsetFromCenterline = player.LateralOffset - carrier.Geometry.centerlineDistance --feet
            local longitudinalOffset = player.LongitudinalOffset - carrier.Geometry.sternDistance --feet from stern
            local distanceToWire = (player.LongitudinalOffset - targetWireLocation) * -1 --feet. Negative value means you already flew past the wire.            
            local maxSternCrossingAltitude = flightSegments[9].altitude.max --feet
            local minSternCrossingAltitude = 20 --feet
            local speedRelativeToCarrier = (player.Speed - carrier.Speed == 0) and 0.1 or (player.Speed - carrier.Speed) --knots (protect against divide by zero)
            local climbRateAtTouchdown = -280 --ft/min. Tune this number for appropriate cut signal timing.  If the signal seems early, make this number smaller (more negative)
            climbRateAtTouchdown = climbRateAtTouchdown + player.ClimbRate -- adjust for any climb rate at the moment
            climbRateAtTouchdown = climbRateAtTouchdown/101.3 --the above line converted to knots for the following equation
            local requiredGlideSlopeForCutSignal= math.atan(-climbRateAtTouchdown / speedRelativeToCarrier) --radians
            requiredGlideSlopeForCutSignal = (requiredGlideSlopeForCutSignal == 0) and 0.1 or requiredGlideSlopeForCutSignal --protect against divide by zero
            local distanceForCutSignal = heightAboveDeck / math.tan(requiredGlideSlopeForCutSignal) --feet, astern of target wire is a positive value
            local targetBankAngleForGrooveEntry = (relativeCourseToCarrier > 30) and 40 or 20 --degrees. This is a tuning parameter to help time the turn into the groove correctly. If LSO gives signal too late, make this number smaller
            local approxTurnRadius = (player.Speed^2 / (9.81 * math.tan(math.rad(targetBankAngleForGrooveEntry)))) * 3.281 --feet. This is the distance it would take to make a turn at the target bank angle for groove entry at the current speed
            local distanceForStartOfTurn = approxTurnRadius * (1-math.cos(math.rad(math.abs(relativeCourseToCarrier)))) --feet. This is the distance from the port edge of the groove where the plane should ideally start its' turn to be lined up with the runway
            local targetLongitudinalOffset = approxTurnRadius*math.sin(math.rad(math.abs(relativeCourseToCarrier))) - distanceForStartOfTurn/math.tan(math.rad(math.abs(relativeCourseToCarrier))) --feet behind the 175 yd target groove entry for the initial aiming target
            targetLongitudinalOffset = targetLongitudinalOffset / 8 --tuning parameter to help hit the groove at proper distance. If you keep hitting the groove too long while following the LSO, divide by a larger number.

            printDebug(string.format("Target longitudinal offset: %.2f ft", targetLongitudinalOffset))

            --find out how far out of acceptable limits the player is regarding altitude
            if heightAboveDeck > maxSternCrossingAltitude then
                --too high
                altitudeOffset = heightAboveDeck - maxSternCrossingAltitude --feet
            elseif heightAboveDeck < minSternCrossingAltitude then
                --too low
                altitudeOffset = heightAboveDeck - minSternCrossingAltitude --feet. should always be a negative value which means too low
            else
                --should get a roger signal for altitude, but I'll return the value here showing offset from the nominal target value for informational purposes and for potential future use in more advanced LSO signal logic
                altitudeOffset = 0
            end

            --ref note: at 30' crossing height and a distance of 84' feet between wire 1 and the stern, the glide slope works out to around 20 degrees for the cut signal
            --USF-77 says the cut signal is given about 10 feet astern and 20 feet above the deck

            steerLogic = "aimingPoint"
            local iteratedAimingPoint = {x=0, y=0, z=0}

            --find the aiming point which is located on centerline 175 yds behind boat, then once in groove it switches to ship stern  

            --get the vec3 of the aiming point for a carrier moving due north
            local originalAimingPoint = {x=carrier.CurrentPosition.x, y=carrier.CurrentPosition.y, z=carrier.CurrentPosition.z} --initialize the aiming point variable
            --printDebug(string.format("Carrier current position: x: %.2f, y: %.2f, z: %.2f", carrier.CurrentPosition.x, carrier.CurrentPosition.y, carrier.CurrentPosition.z))
            if distanceToWire < 300 or (distanceToWire < 400 and distanceToWire <= distanceForCutSignal and heightAboveDeck <= maxSternCrossingAltitude) or (distanceToWire < 400 and heightAboveDeck > maxSternCrossingAltitude) then
                env.info(string.format("%s within distance for cut signal (%.2f ft) and at or below max stern crossing altitude (%.2f ft above deck)", player.Name, distanceToWire, heightAboveDeck))
                steerLogic = "decideCutOrWaveoff"
            elseif longitudinalOffset < -450 and longitudinalOffset > -550 then
                if player.SpeedIAS > 90 then
                    steerLogic = "none-tooFast"
                elseif player.SpeedIAS < 80 then
                    steerLogic = "none-tooSlow"
                end
            elseif player.CurrentFlightSegment == 7 and lateralOffsetFromPortSide < (distanceForStartOfTurn * -1) then
                --set it behind the 175 yd target
                local targetOffset = 175*3 + targetLongitudinalOffset --feet
                originalAimingPoint.x = originalAimingPoint.x + (carrier.Geometry.sternDistance - targetOffset)/3.28084 --meters
                originalAimingPoint.z = originalAimingPoint.z + carrier.Geometry.portDistance/3.28084 --meters
                --printDebug(string.format("Original aiming point coordinates (%d yds behind): x: %.2f, y: %.2f, z: %.2f", targetOffset/3, originalAimingPoint.x, originalAimingPoint.y, originalAimingPoint.z))
            elseif longitudinalOffset < -600 then
                --initial entry into the groove, so set the aiming point to the stern of the ship for better steering control
                originalAimingPoint.x = originalAimingPoint.x + carrier.Geometry.sternDistance/3.28084 --meters
                originalAimingPoint.z = originalAimingPoint.z + carrier.Geometry.centerlineDistance/3.28084 --meters
                steerLogic = "stern"
            elseif longitudinalOffset >= -600 and relativeCourseToCarrier < 3 then
                --in the groove
                originalAimingPoint.x = originalAimingPoint.x + carrier.Geometry.bowDistance/3.28084 --meters
                originalAimingPoint.z = originalAimingPoint.z + carrier.Geometry.centerlineDistance/3.28084 --meters
                steerLogic = "localizer"
                --printDebug(string.format("%s in the groove %.2f ft astern and lateral offset from centerline of %.2f ft", player.Name, longitudinalOffset, lateralOffsetFromCenterline))
                if heightAboveDeck < 0 then 
                    player.ReasonForWaveoff = "Below deck level"
                    landingDecision = "waveoff"
                end
            end

            --printDebug(string.format("Steering logic: %s", steerLogic))

            if steerLogic == "aimingPoint" or steerLogic == "stern" then

                local rotatedAimingPoint
                local distToAimingPoint
                local timeToAimingPoint
                local carrierDistanceTraveled
                iteratedAimingPoint = {x = originalAimingPoint.x, y = originalAimingPoint.y, z = originalAimingPoint.z}

                --perform 3 iterations for accuracy of the aiming point
                if steerLogic == "aimingPoint" then
                    for i=1,3 do
                        --rotate the aiming point around the carrier so that it is accurate for the current heading of the carrier
                        rotatedAimingPoint = rotatePoint(iteratedAimingPoint, carrier.CurrentPosition, carrier.TrueCourse)
                        --determine how far you are from the aiming point, then figure out the time it would take to get there
                        distToAimingPoint = calculateDistance2D(player.CurrentPosition, rotatedAimingPoint) --meters
                        timeToAimingPoint = distToAimingPoint / player.Speed --time in seconds
                        --printDebug(string.format("Time to aiming point: %.2f seconds", timeToAimingPoint))

                        --now figure out how far the carrier will have moved in that time based on its' speed, and then adjust the aiming point accordingly so that it is where the carrier will be when the player reaches it
                        carrierDistanceTraveled = carrier.Speed * timeToAimingPoint --meters
                        --printDebug(string.format("Carrier distance traveled in that time: %.2f meters", carrierDistanceTraveled))

                        --apply the offset to the aiming point
                        iteratedAimingPoint.x = originalAimingPoint.x + carrierDistanceTraveled
                        --printDebug(string.format("Iterated aiming point coordinates: x: %.2f, y: %.2f, z: %.2f", iteratedAimingPoint.x, iteratedAimingPoint.y, iteratedAimingPoint.z))
                    end
                end

                --rotate the aiming point around the carrier so that it is accurate for the current heading of the carrier
                rotatedAimingPoint = rotatePoint(iteratedAimingPoint, carrier.CurrentPosition, carrier.TrueCourse)
                --printDebug(string.format("Rotated aiming point coordinates: x: %.2f, y: %.2f, z: %.2f", rotatedAimingPoint.x, rotatedAimingPoint.y, rotatedAimingPoint.z))

                --debug: visualization of the target point
                --local flareLoc = {x = rotatedAimingPoint.x, y = rotatedAimingPoint.y + 22, z = rotatedAimingPoint.z} --add a small offset to the flare location so that it doesn't get obscured by the debug mark for the aiming point
                --trigger.action.signalFlare(flareLoc, 2, 0) --debug

                --get the heading delta between the player's current heading and the heading to the aiming point
                headingToAimingPoint = calculateTrueBearing(player.CurrentPosition, rotatedAimingPoint) --degrees
                --printDebug(string.format("Heading to aiming point: %.2f degrees", headingToAimingPoint))
                headingDeltaToAimingPoint = headingDelta(player.TrueHeading, headingToAimingPoint) --degrees, using true hdg instead of crs feels better after testing.
                --printDebug(string.format("Heading delta to aiming point: %.2f degrees", headingDeltaToAimingPoint))
            end

            --[[
            There is a matrix of images to select from, filenames 0.png, 13.png, etc.
            (00: Very high / Turn Very left)     ,(01: Very high / Turn Slightly left)     ,(02: Very high / Centered)     ,(03: Very high / Turn Slightly right)     ,(04: Very high / Turn Very right)
            (10: Slightly high / Turn Very left) ,(11: Slightly high / Turn Slightly left) ,(12: Slightly high / Centered) ,(13: Slightly high / Turn Slightly right) ,(14: Slightly high / Turn Very right)
            (20: Centered / Turn Very left)      ,(21: Centered / Turn Slightly left)      ,(22: Centered  / Centered)     ,(23: Centered  / Turn Slightly right)     ,(24: Centered / Turn Very right)
            (30: Slightly low / Turn Very left)  ,(31: Slightly low / Turn Slightly left)  ,(32: Slightly low / Centered)  ,(33: Slightly low / Turn Slightly right)  ,(34: Slightly low / Turn Very right)
            (40: Very low / Turn Very left)      ,(41: Very low / Turn Slightly left)      ,(42: Very low / Centered)      ,(43: Very low / Turn Slightly right)      ,(44: Very low / Turn Very right)
            ]]

            if steerLogic == "aimingPoint" or steerLogic == "stern" then
                if headingDeltaToAimingPoint < -7 then
                    onesDigit = 0
                elseif headingDeltaToAimingPoint < -3 then
                    onesDigit = 1
                elseif headingDeltaToAimingPoint > 7 then
                    onesDigit = 4
                elseif headingDeltaToAimingPoint > 3 then
                    onesDigit = 3
                else
                    onesDigit = 2
                end
            end

            if steerLogic == "localizer" then
                local localizerOffset = radToDeg(math.atan(lateralOffsetFromCenterline / (-longitudinalOffset + carrier.Geometry.length))) -- 0 to 360 degrees
                localizerOffset = (localizerOffset > 180) and localizerOffset - 360 or localizerOffset --convert to a value between -180 and 180 for easier logic later.
                if localizerOffset < -3 then
                    onesDigit = 4
                elseif localizerOffset < -1 then
                    onesDigit = 3
                elseif localizerOffset > 3 then
                    onesDigit = 0
                elseif localizerOffset > 1 then
                    onesDigit = 1
                else
                    onesDigit = 2
                end
            end

            if steerLogic ~= "decideCutOrWaveoff" and steerLogic ~= "none-tooFast" and steerLogic ~= "none-tooSlow" then
                --no waveoff condition, player is still approaching...
                if altitudeOffset > 20 then
                    tensDigit = 0
                elseif altitudeOffset > 0 then
                    tensDigit = 1
                elseif altitudeOffset < -10 then
                    tensDigit = 4
                elseif altitudeOffset < 0 then
                    tensDigit = 3
                else
                    tensDigit = 2
                end
            else
                if player.ReasonForWaveoff ~= "Below deck level" then --check here if waveoff was already triggered for being too low, otherwise make a decision
                    landingDecision = makeLandingDecision(player, carrier, heightAboveDeck, lateralOffsetFromCenterline)
                    env.info(string.format("LSO's landing decision for %s: %s. Reason for waveoff (if applicable): %s", player.Name, landingDecision, player.ReasonForWaveoff))
                end
                if landingDecision == "waveoff" then
                    player.WaveoffStartTimer = timer.getTime()
                end
                --printDebug(string.format("Landing decision: %s. Reason for waveoff (if applicable): %s", landingDecision, player.ReasonForWaveoff))
            end
        end

        --printDebug(string.format("Steer logic: %s, Landing decision: %s, Altitude offset: %.1f ft, Lateral offset: %.1f ft", steerLogic, landingDecision, altitudeOffset, lateralOffset))

        if landingDecision == "cut" then
            fileName = "cut.png"
            displayTime = 3
        elseif steerLogic == "none-tooFast" then
            fileName = "fast.png"
        elseif steerLogic == "none-tooSlow" then
            fileName = "slow.png"
        elseif landingDecision == "waveoff" then
            fileName = "waveoff.png"
            displayTime = 10
        elseif landingDecision == "noneYet" then
            --printDebug("Player is not in waveoff timer window and steer logic is not decideCutOrWaveoff, so proceeding with regular LSO logic for file name selection.")
            fileName = tostring(tensDigit) .. tostring(onesDigit) .. ".png"
        else
            --printDebug(string.format("No change to LSO image. Current image: %s", player.LastLSOImg))
        end

        if fileName ~= player.LastLSOImg then
            player.LastLSOImg = fileName --update the player's last LSO image shown so that it doesn't keep showing the same image if the player is holding a steady position
            --outPictureForUnit(unitID, fileName, displayTime, clearView, startDelay, hAlign, vAlign, size, sizeUnits)
            outPictureForUnit(player.UnitID, fileName, displayTime, clearView, 0, hAlign, vAlign, size, 0, 255)
        end

    --run an animation loop for waveoff
    elseif (player.LastLSOImg == "waveoff.png" or player.LastLSOImg == "waveoff3.png") and (timer.getTime() - player.WaveoffStartTimer < 5.5) then
        if player.LastLSOImg == "waveoff.png" then
            fileName = "waveoff3.png"
            player.LastLSOImg = "waveoff3.png"
        elseif player.LastLSOImg == "waveoff3.png" then
            fileName = "waveoff.png"
            player.LastLSOImg = "waveoff.png"
        end
        displayTime = math.floor(refreshRateUpdatePlayerData * 2 + .5) --round up to nearest integer because a decimal causes the picture to stay indefinitely
        outPictureForUnit(player.UnitID, fileName, displayTime, clearView, 0, hAlign, vAlign, size, 0, 255)
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--update the data for each player in the players table, and remove any players that are no longer active
local function updatePlayerData()
    --env.info("Updating player data...") --debug
    for idx, player in ipairs(players) do

        if not (player and player.Unit and player.Unit:isExist() and player.Unit:isActive() and player.Unit:getLife() > 1) then
            table.remove(players, idx)
        else
            -- player is active and alive, update its data

            --first, get the latest information for the carrier this player is assigned to
            local assignedCarrier = nil
            for _, carrier in ipairs(carriers) do
                if carrier.Unit and carrier.Unit:isActive() and carrier.Unit:getLife() > 1 and carrier.UnitName == player.CarrierAssigned then
                    assignedCarrier = carrier
                    break
                end
            end
            if not assignedCarrier then
                env.info("Error: No carriers found")
                return
            end

            --now update the player's data
            player.PreviousPosition = {x=player.CurrentPosition.x, y=player.CurrentPosition.y, z=player.CurrentPosition.z}
            player.PreviousSpeedIAS = player.SpeedIAS
            player.CurrentPosition = player.Unit:getPoint()
            player.TrueCourse = calculateTrueBearing(player.PreviousPosition, player.CurrentPosition)
            player.MagneticCourse = player.TrueCourse + mist.getNorthCorrection(player.CurrentPosition) --degrees
            player.MagneticHeading = radToDeg(mist.getHeading(player.Unit)) --degrees
            player.TrueHeading = radToDeg(mist.getHeading(player.Unit, true)) --degrees
            player.Speed = {}
            player.Speed = player.Unit:getVelocity() --m/s
            player.Speed = math.sqrt(player.Speed.x^2 + player.Speed.y^2 + player.Speed.z^2) --m/s
            player.SpeedIAS = computeIAS(player) --kts
            if (timer.getTime() - player.PreviousPositionTime) ~= 0 then --protect against division by zero
                player.ClimbRate = (player.CurrentPosition.y - player.PreviousPosition.y) / (timer.getTime() - player.PreviousPositionTime) * 196.85 --ft/min
            end
            player.PreviousPositionTime = timer.getTime()
            player.BankAngle = mist.getRoll(player.Unit) * 180 / math.pi --degrees. Do not use the radToDeg fucntion here because we want negative values for left bank
            player.AltitudeAGL = getAltitudeAGLft(player.Unit)
            player.LongitudinalOffset, player.LateralOffset = computeOffsets(player, assignedCarrier)
            player.Pitch = mist.getPitch(player.Unit) * 180 / math.pi --degrees. Do not use the radToDeg fucntion here because we want negative values for left bank
            if player.CurrentFlightSegment > 6 and player.CurrentFlightSegment < 10 then
                player.GearState = player.Unit:getDrawArgumentValue(aircraftParams[player.AircraftType].leftGearArg) * player.Unit:getDrawArgumentValue(aircraftParams[player.AircraftType].rightGearArg)
                player.HookState = player.Unit:getDrawArgumentValue(aircraftParams[player.AircraftType].hookArg)
                player.FlapState = player.Unit:getDrawArgumentValue(aircraftParams[player.AircraftType].flapArg1) * player.Unit:getDrawArgumentValue(aircraftParams[player.AircraftType].flapArg2)
            elseif not player.Unit:inAir() then
                player.WingFoldState = player.Unit:getDrawArgumentValue(aircraftParams[player.AircraftType].wingFoldArg)
            end
            player.HasDeductionsForThisSegment = false --reset flag

            --trigger.action.outText(string.format("Gear: %.1f | Hook: %.1f | Flaps: %.1f | Wings: %.1f", player.GearState, player.HookState, player.FlapState, player.WingFoldState), 1, true) --debug

            local distanceToInitialTZ = calculateDistance2D(player.CurrentPosition, assignedCarrier.InitialTZPosition) --meters
            if player.InsideInitialTZ and distanceToInitialTZ > (2 * initialTZRadius * .3048) then --Wait until the player is well outside the initial TZ before resetting this flag. Once this flag is false, stop checking on it here. It is rechecked in checkForNewPlayers()
                player.InsideInitialTZ = isInsideInitialTZ(player, assignedCarrier)
            end

            --keep track of elevation gains for scoring of descent rate control, from initial pass to stern crossing
            if player.CurrentFlightSegment >= 2 and player.CurrentFlightSegment <= 9 then
                if player.CurrentPosition.y > player.PreviousPosition.y + allowableClimbRate then
                    local elevationGain = player.CurrentPosition.y - player.PreviousPosition.y
                    player.ElevationGain = player.ElevationGain + elevationGain
                end
            end
            --keep track of speed gains for scoring of speed control
            if player.CurrentFlightSegment >= 2 and player.CurrentFlightSegment <= 9 then
                if player.SpeedIAS > player.PreviousSpeedIAS + allowableSpeedRate then
                    local speedIASGain = player.SpeedIAS - player.PreviousSpeedIAS
                    player.SpeedIASGain = player.SpeedIASGain + speedIASGain
                end
            end

            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 0: SHOW WELCOME MESSAGE
            if player.CurrentFlightSegment == 0 then

                local crosswindDirectionFrom
                if assignedCarrier.CrosswindComponent < 0 then
                    crosswindDirectionFrom = "from port"
                elseif assignedCarrier.CrosswindComponent > 0 then
                    crosswindDirectionFrom = "from starboard"
                else
                    crosswindDirectionFrom = ""
                end

                --message1 is used for the on-screen text display
                local message1 = ""
                if scoreSummaryDisplayTime > 0 then
                    message1 = "Now active: WWII Recovery Grading Script, by GTFreeFlyer"
                    message1 = string.format("%s\nBRC: %03d | WOD: %.0f kt", message1, assignedCarrier.MagneticCourse, metersPerSecToKts(assignedCarrier.WOD))
                else
                    message1 = string.format("BRC: %03d | WOD: %.0f kt", assignedCarrier.MagneticCourse, metersPerSecToKts(assignedCarrier.WOD))
                end
                if math.abs(assignedCarrier.CrosswindComponent) > 1 then
                    message1 = string.format("%s | Crosswind: %.1f kt %s", message1, math.abs(metersPerSecToKts(assignedCarrier.CrosswindComponent)), crosswindDirectionFrom)
                end
                env.info("Display to " .. player.Name .. ": " .. message1)
                trigger.action.outSoundForUnit(player.UnitID, notificationSound)
                trigger.action.outTextForUnit(player.UnitID, message1, 20)

                --message2 and 3 are used for the score summary and always includes the crosswind
                --Atmospheric properties at altitude
                local measurePoint = {x= assignedCarrier.CurrentPosition.x, y=0, z= assignedCarrier.CurrentPosition.z} --we want sea-level pressure for the altimeter
                local temp, pres = atmosphere.getTemperatureAndPressure(measurePoint) --Kelvin, Pascals
                pres = pres * 0.0002953 --convert Pascals to inHg
                local message2 = string.format("Carrier: %s | Altimeter: %.2f inHg", assignedCarrier.UnitName, pres)
                local message3 = string.format("WOD: %.1f kt | Crosswind: %.1f kt %s", metersPerSecToKts(assignedCarrier.WOD), math.abs(metersPerSecToKts(assignedCarrier.CrosswindComponent)), crosswindDirectionFrom)
                player.ScoreSummary = string.format("%s\nCONDITIONS:", player.ScoreSummary)
                player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, message2)
                player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, message3)

                player.LastLSOImg = '' --reset the last LSO image shown so that it doesn't interfere with the LSO logic
                player.CurrentFlightSegment = 1
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 1: INITIAL PASS
            elseif player.CurrentFlightSegment == 1 then

                --check segment termination condition(s), then assign scoring (when the player passes abeam the carrier)
                if player.Speed < assignedCarrier.Speed + 1 then
                    --this will catch if the player decided to do a straight in approach and caught a wire before passing the carrier's center point
                    env.info("Removed " .. player.Name .. " from list due to straight in approach and trap")
                    table.remove(players, idx)
                elseif player.LongitudinalOffset >= 0 then
                    --player has passed abeam the carrier
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)
                    env.info(string.format("%s has passed abeam the carrier", player.Name))

                    player.SpeedIASRecorded = {player.SpeedIAS}
                    player.AltitudeAGLRecorded = {player.AltitudeAGL}
                    scoreSpeed(player)
                    scoreAltitude(player, assignedCarrier)

                    --check lateral distance from carrier
                    local minLimit = flightSegments[player.CurrentFlightSegment].lateralOffset.min
                    local maxLimit = flightSegments[player.CurrentFlightSegment].lateralOffset.max
                    scoreLateralOffset(player, minLimit, maxLimit)

                    if not player.HasDeductionsForThisSegment then
                        player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, getRandomPraise())
                        env.info(string.format("%s no deductions for this segment", player.Name))
                    end

                    player.CurrentFlightSegment = 2 --move to the next flight segment 

                    --reset properties for the next segment
                    player.PositionAtStartofSegment =  {x=player.CurrentPosition.x, y=player.CurrentPosition.y, z=player.CurrentPosition.z}
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 2: UPWIND
            elseif player.CurrentFlightSegment == 2 then

                --collect speedIAS and altitude data for analysis of averages in segment
                table.insert(player.SpeedIASRecorded, player.SpeedIAS)
                table.insert(player.AltitudeAGLRecorded, player.AltitudeAGL)

                --check segment termination condition(s), then assign scoring (when the player starts the break turn)
                if player.Speed < assignedCarrier.Speed + 1 then
                    --this will catch if the player decided to do a straight in approach and caught a wire after passing the carrier's center point
                    env.info("Removed " .. player.Name .. " from list due to straight in approach and trap")
                    table.remove(players, idx)
                elseif player.BankAngle <= -20  or player.LateralOffset < assignedCarrier.Geometry.starboardDistance then
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)
                    env.info(string.format("%s started the break turn", player.Name))

                    scoreSpeed(player)
                    scoreAltitude(player, assignedCarrier)
                    scoreStraightCourse(player, assignedCarrier)

                    --check for properly timed turn
                    local minLimit = flightSegments[player.CurrentFlightSegment].longitudinalOffset.min + assignedCarrier.Geometry.bowDistance
                    local maxLimit = flightSegments[player.CurrentFlightSegment].longitudinalOffset.max
                    scoreLongitudinalOffset(player, minLimit, maxLimit, assignedCarrier)

                    if not player.HasDeductionsForThisSegment then
                        player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, getRandomPraise())
                        env.info(string.format("%s no deductions for this segment", player.Name))
                    end

                    player.CurrentFlightSegment = 3 --move to the next flight segment

                    --reset properties for the next segment
                    player.PositionAtStartofSegment = {x=player.CurrentPosition.x, y=player.CurrentPosition.y, z=player.CurrentPosition.z}
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 3: BREAK
            elseif player.CurrentFlightSegment == 3 then

                --collect speedIAS and altitude data for analysis of averages in segment
                table.insert(player.SpeedIASRecorded, player.SpeedIAS)
                table.insert(player.AltitudeAGLRecorded, player.AltitudeAGL)

                --collect bank angle data for analysis of smoothness of turn, etc.
                table.insert(player.BankAnglesRecorded, player.BankAngle)

                --check segment termination condition(s), then assign scoring (when the player has turned 90 degrees left)
                relativeCourse = getRelativeCourse(player, assignedCarrier)
                --env.info(string.format("%s's relative course to the carrier: %.2f degrees", player.Name, relativeCourse)) --debug
                if relativeCourse <= 270 and relativeCourse > 180 then
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)
                    env.info(string.format("%s now flying the crosswind leg", player.Name))

                    scoreBankAngle(player)

                    if not player.HasDeductionsForThisSegment then
                        player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, getRandomPraise())
                        env.info(string.format("%s no deductions for this segment", player.Name))
                    end

                    player.CurrentFlightSegment = 4 --move to the next flight segment                    

                    --reset properties for the next segment
                    player.PositionAtStartofSegment =  {x=player.CurrentPosition.x, y=player.CurrentPosition.y, z=player.CurrentPosition.z}
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 4: TURN TO DOWNWIND
            elseif player.CurrentFlightSegment == 4 then

                --collect speedIAS and altitude data for analysis of averages in segment
                table.insert(player.SpeedIASRecorded, player.SpeedIAS)
                table.insert(player.AltitudeAGLRecorded, player.AltitudeAGL)

                --collect bank angle data for analysis of smoothness of turn, etc.
                table.insert(player.BankAnglesRecorded, player.BankAngle)

                --check segment termination condition(s), then assign scoring (when the player has turned downwind)
                relativeCourse = getRelativeCourse(player, assignedCarrier)
                --printDebug(string.format("%s's relative course to the carrier: %.2f degrees", player.Name, relativeCourse))
                if relativeCourse <= 185 and relativeCourse > 100 then
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)
                    env.info(string.format("%s finished the turn to downwind", player.Name))

                    scoreBankAngle(player)

                    if not player.HasDeductionsForThisSegment then
                        player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, getRandomPraise())
                        env.info(string.format("%s no deductions for this segment", player.Name))
                    end

                    player.CurrentFlightSegment = 5 --move to the next flight segment

                    --reset properties for the next segment
                    player.PositionAtStartofSegment = {x=player.CurrentPosition.x, y=player.CurrentPosition.y, z=player.CurrentPosition.z}
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 5: DOWNWIND
            elseif player.CurrentFlightSegment == 5 then

                --collect speedIAS and altitude data for analysis of averages in segment
                table.insert(player.SpeedIASRecorded, player.SpeedIAS)
                table.insert(player.AltitudeAGLRecorded, player.AltitudeAGL)

                --check segment termination condition(s), then assign scoring (when the player has banked more than 20 deg left to start base leg)
                if player.BankAngle <= -20 and player.LongitudinalOffset < assignedCarrier.Geometry.bowDistance then
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)
                    env.info(string.format("%s started the base leg turn", player.Name))

                    scoreSpeed(player)
                    scoreAltitude(player, assignedCarrier)

                    --check for properly timed turn
                    local minLimit = assignedCarrier.Geometry.sternDistance
                    local maxLimit = assignedCarrier.Geometry.bowDistance
                    scoreLongitudinalOffset(player, minLimit, maxLimit, assignedCarrier)

                    --check lateral distance from carrier
                    minLimit = flightSegments[player.CurrentFlightSegment].lateralOffset.min
                    maxLimit = flightSegments[player.CurrentFlightSegment].lateralOffset.max
                    scoreLateralOffset(player, minLimit, maxLimit)

                    if not player.HasDeductionsForThisSegment then
                        player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, getRandomPraise())
                        env.info(string.format("%s no deductions for this segment", player.Name))
                    end

                    player.CurrentFlightSegment = 6 --move to the next flight segment  
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 6: TURN TO BASE
            elseif player.CurrentFlightSegment == 6 then

                --collect speedIAS and altitude data for analysis of averages in segment
                table.insert(player.SpeedIASRecorded, player.SpeedIAS)
                table.insert(player.AltitudeAGLRecorded, player.AltitudeAGL)

                --check segment termination condition(s), then assign scoring (when the player has finished the first 90 deg of turn towards the boat)
                relativeCourse = getRelativeCourse(player, assignedCarrier)
                --printDebug(string.format("%s's relative course to the carrier: %.2f degrees", player.Name, relativeCourse))
                if relativeCourse <= 90 then
                    env.info(string.format("%s finished the 1st 90 deg of turn towards the boat", player.Name))
                    player.CurrentFlightSegment = 7 --move to the next flight segment
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 7: GROOVE ENTRY
            elseif player.CurrentFlightSegment == 7 then

                --collect speedIAS and altitude data for analysis of averages in segment
                table.insert(player.SpeedIASRecorded, player.SpeedIAS)
                table.insert(player.AltitudeAGLRecorded, player.AltitudeAGL)

                relativeCourse = getRelativeCourse(player, assignedCarrier)
                if showLSOSignals then showLSO(player, assignedCarrier) end

                --check segment termination condition(s), then assign scoring (when the player has finished the turn towards final)
                if player.LateralOffset > assignedCarrier.Geometry.portDistance then
                    player.CurrentFlightSegment = 8 --move to the next flight segment
                    player.LongitudinalOffsetAtStartofSegment = player.LongitudinalOffset - assignedCarrier.Geometry.sternDistance --distance to stern, for scoring the next segment
                    env.info(string.format("%s entered the groove. LongitudinalOffset: %.2f. sternDistance: %.2f. LongitudinalOffsetAtStartofSegment: %.2f", player.Name, player.LongitudinalOffset, assignedCarrier.Geometry.sternDistance, player.LongitudinalOffsetAtStartofSegment))

                --check longitudinal offset to see if player has already passed fwd of the stern before hitting the groove, so we'll have to skip the final approach segment and apply deductions here
                elseif player.LongitudinalOffset > assignedCarrier.Geometry.sternDistance then
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment+1].name)
                    player.ScoreSummary = string.format("%s\n -Skipped segment", player.ScoreSummary)

                    if not player.HasDeductionsForThisSegment then
                        player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, getRandomPraise())
                        env.info(string.format("%s no deductions for this segment", player.Name))
                    end

                    --In the groove...
                    player.CurrentFlightSegment = 8
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)
                    player.ScoreSummary = string.format("%s\n -Skipped segment | -10 pts", player.ScoreSummary)
                    player.Score = player.Score - 10
                    env.info(string.format("%s skipped final approach segment. Deduction: 10 points", player.Name))

                    --Stern Crossing...
                    player.CurrentFlightSegment = 9
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)

                    player.HasDeductionsForThisSegment = false
                    player.SpeedIASRecorded = {player.SpeedIAS}
                    player.AltitudeAGLRecorded = {player.AltitudeAGL}

                    scoreSpeed(player)
                    scoreAltitude(player, assignedCarrier)
                    scoreRunwayAlignment(player, assignedCarrier)
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 8: IN THE GROOVE (Final approach)
            elseif player.CurrentFlightSegment == 8 then

                --debug
                --trigger.action.outText("In the groove", 1, true)

                --collect speedIAS and altitude data for analysis of averages in segment
                table.insert(player.SpeedIASRecorded, player.SpeedIAS)
                table.insert(player.AltitudeAGLRecorded, player.AltitudeAGL)

                if showLSOSignals then showLSO(player, assignedCarrier) end

                --check segment termination condition(s), then assign scoring (when the player has crossed the stern)                
                if player.LongitudinalOffset >= assignedCarrier.Geometry.sternDistance then
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)

                    --check for proper length of final
                    local minLimit = flightSegments[player.CurrentFlightSegment].longitudinalOffset.min
                    local maxLimit = flightSegments[player.CurrentFlightSegment].longitudinalOffset.max
                    scoreLongitudinalOffset(player, minLimit, maxLimit, assignedCarrier)

                    if not player.HasDeductionsForThisSegment then
                        player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, getRandomPraise())
                        env.info(string.format("%s no deductions for this segment", player.Name))
                    end

                    env.info(string.format("%s crossed the stern", player.Name))

                    player.CurrentFlightSegment = 9 --move to the next flight segment
                    player.HasDeductionsForThisSegment = false
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)

                    player.SpeedIASRecorded = {player.SpeedIAS}
                    player.AltitudeAGLRecorded = {player.AltitudeAGL}

                    scoreSpeed(player)
                    scoreAltitude(player, assignedCarrier)
                    scoreRunwayAlignment(player, assignedCarrier)

                    if not player.HasDeductionsForThisSegment then
                        player.ScoreSummary = string.format("%s\n -%s", player.ScoreSummary, getRandomPraise())
                        env.info(string.format("%s no deductions for this segment", player.Name))
                    end

                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 9: STERN CROSSING
            elseif player.CurrentFlightSegment == 9 then

                if showLSOSignals then showLSO(player, assignedCarrier) end

                --check segment termination condition(s), then assign scoring (when the player has come to a stop)
                if player.Speed < assignedCarrier.Speed + 0.5 and player.LongitudinalOffset < assignedCarrier.Geometry.bowDistance then
                    player.CurrentFlightSegment = 10 --move to the next flight segment
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment].name)

                    local wire, penalty = detectWire(player, assignedCarrier)
                    local hdgDelta = math.abs(headingDelta(player.MagneticHeading, assignedCarrier.MagneticCourse)) --used in a condition below

                    if player.ReasonForWaveoff ~= "none" then
                        --player got a waveoff signal but landed anyway                        
                        player.ScoreSummary = string.format("%s\n -Ignored mandatory waveoff signal | -10.0 pts", player.ScoreSummary)
                        player.ScoreSummary = string.format("%s\n -Reason for waveoff: %s", player.ScoreSummary, player.ReasonForWaveoff)
                        player.Score = player.Score - 10
                        env.info(string.format("%s waved off on landing. Reason for waveoff: %s", player.Name, player.ReasonForWaveoff))
                        player.HasDeductionsForThisSegment = true
                    end

                    --check pitch to make sure plane didn't noseover and come to a stop
                    if player.Pitch < -10 then
                        player.ScoreSummary = string.format("%s\n -Noseover on landing | -10.0 pts", player.ScoreSummary)
                        player.Score = player.Score - 10
                        env.info(string.format("%s nosed over on landing. Deduction: 10 points", player.Name))
                        player.HasDeductionsForThisSegment = true
                        player.CurrentFlightSegment = 15 --move to the next flight segment

                    --also check for heading alignment to make sure plane didn't skid sideways into a stop
                    elseif hdgDelta > 15 then
                        player.ScoreSummary = string.format("%s\n -Skidded to a stop | -10.0 pts", player.ScoreSummary)
                        player.Score = player.Score - 10
                        env.info(string.format("%s skidded to a stop. Deduction: 10 points", player.Name))
                        player.HasDeductionsForThisSegment = true
                        player.CurrentFlightSegment = 15 --move to the next flight segment

                    --missed all the wires but got lucky and came to a stop on the deck
                    elseif wire == -99 and player.AltitudeAGL > 20 then
                        player.ScoreSummary = string.format("%s\n -Missed all the wires but got lucky (-8.0 pts)", player.ScoreSummary)
                        player.Score = player.Score - 8
                        env.info(string.format("%s came to a stop well past the last wire. Deduction: 8 points. (LongitudinalOffset: %.2f ft, Position.y: %.2f m, Pitch: %.2f deg, Heading Delta: %.2f deg)", player.Name, player.LongitudinalOffset, player.CurrentPosition.y, player.Pitch, hdgDelta))
                        player.HasDeductionsForThisSegment = true
                        player.CurrentFlightSegment = 15 --move to the next flight segment

                    --player must have caught a wire to come to a stop on the deck at this point, so detect which wire was caught and assign scoring    
                    elseif wire > 0 then
                        player.ScoreSummary = string.format("%s\n -Caught wire %d.", player.ScoreSummary, wire)
                        if penalty > 0 then
                            player.ScoreSummary = string.format("%s (A bit long) | -%.1f pts", player.ScoreSummary, penalty)
                            player.HasDeductionsForThisSegment = true
                        else
                            player.ScoreSummary = string.format("%s %s", player.ScoreSummary, getRandomPraise())
                        end

                        env.info(string.format("%s caught wire %d (-%.2f pts) (LongitudinalOffset: %.2f ft, Position.y: %.2f m, Pitch: %.2f deg, Heading Delta: %.2f deg)", player.Name, wire, penalty, player.LongitudinalOffset, player.CurrentPosition.y, player.Pitch, hdgDelta))

                        player.Score = player.Score - penalty
                        player.TimeAtStartofSegment = timer.getTime() --start the timer for the wire caught segment
                        player.LongitudinalOffsetAtStartofSegment = player.LongitudinalOffset --record the longitudinal offset to detect movement after catching the wire
                        trigger.action.outSoundForUnit(player.UnitID, notificationSound)
                        trigger.action.outTextForUnit(player.UnitID, "Move quickly to front quarter of the boat to get your grade", 10)
                    end

                --check other segment termination condition(s), then assign scoring (when the player has boltered)
                elseif player.LongitudinalOffset > assignedCarrier.Geometry.bowDistance then
                    player.ScoreSummary = string.format("%s\n%s", player.ScoreSummary, flightSegments[player.CurrentFlightSegment+1].name)
                    if player.ReasonForWaveoff == "none" then
                        env.info(string.format("%s boltered (-10.0)", player.Name))
                        player.ScoreSummary = string.format("%s\n -Bolter! (-10.0)", player.ScoreSummary)
                    else
                        env.info(string.format("%s was waved off (-10.0)", player.Name))
                        player.ScoreSummary = string.format("%s\n -Waved off (-10.0)", player.ScoreSummary)
                        player.ScoreSummary = string.format("%s\n -Reason: %s", player.ScoreSummary, player.ReasonForWaveoff)
                    end
                    player.Score = player.Score - 10
                    player.HasDeductionsForThisSegment = true
                    player.CurrentFlightSegment = 14 --move to the next flight segment
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 10: LANDING
            elseif player.CurrentFlightSegment == 10 then

                --check if player hasn't cleared the deck in sufficient time and time them out
                if timer.getTime() - player.TimeAtStartofSegment > 3 * flightSegments[player.CurrentFlightSegment].time.max then
                    env.info(string.format("%s took too long after catching the wire. Timing out. (-10.0)", player.Name))
                    player.Score = player.Score - 10
                    player.ScoreSummary = string.format("%s\n -Took too long to clear the deck (-10.0)", player.ScoreSummary)
                    player.CurrentFlightSegment = 12 --move to the next flight segment

                --check segment termination condition(s), then assign scoring (when the player moves 34 feet forward, approx. one fuselage length)
                elseif player.LongitudinalOffset >= (player.LongitudinalOffsetAtStartofSegment + 34) then
                    --score time to move forward after catching the wire
                    local timeItTookToMoveForward = timer.getTime() - player.TimeAtStartofSegment
                    env.info(string.format("%s moved forward after catching the wire. Time to move forward: %.2f sec", player.Name, timeItTookToMoveForward))
                    if timeItTookToMoveForward > flightSegments[player.CurrentFlightSegment].time.max then
                        --one point deduction per second over max limit, max 10
                        local deduction = timeItTookToMoveForward - flightSegments[player.CurrentFlightSegment].time.max
                        if deduction > 10 then deduction = 10 end
                        player.Score = player.Score - deduction
                        player.ScoreSummary = string.format("%s\n -Too long to move forward one fuselage length (%.1f sec) | -%.1f pts", player.ScoreSummary, timeItTookToMoveForward, deduction)
                        env.info(string.format("%s took too long to move forward after catching the wire (%.2f seconds). Deduction: %.2f points", player.Name, timeItTookToMoveForward, deduction))
                        player.HasDeductionsForThisSegment = true
                    else
                        --player.ScoreSummary = string.format("%s\n -Moved forward quickly (%.1f seconds)", player.ScoreSummary, timeItTookToMoveForward)
                        env.info(string.format("%s moved forward in a timely manner after catching the wire (%.2f sec)", player.Name, timeItTookToMoveForward))
                    end

                    player.CurrentFlightSegment = 11 --move to the next flight segment
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            --SEGMENT 11: CLEARING DECK
            elseif player.CurrentFlightSegment == 11 then

                --check segment termination condition(s) (when the player moves to the front 1/4 length of the carrier and comes to a stop)
                if player.LongitudinalOffset >= (assignedCarrier.Geometry.bowDistance - assignedCarrier.Geometry.length/4) and player.Speed < assignedCarrier.Speed + 1 then
                    player.CurrentFlightSegment = 12 --move to the next flight segment

                --check other segment termination condition(s) (if player takes off again)
                elseif player.LongitudinalOffset > assignedCarrier.Geometry.bowDistance then
                    player.CurrentFlightSegment = 13
                end
            -----------------------------------------------------------------------------------------------------------------------------------------------------
            ---SEGMENT 12: PARKED
            ---SEGMENT 13: TAKEOFF AGAIN
            ---SEGMENT 14: BOLTER
            ---SEGMENT 15: CRASH LANDING
            else
                --display results and remove inactive or destroyed players from the list  
                env.info(string.format("%s's current position: x=%.2f, y=%.2f, z=%.2f, Pitch: %.2f deg", player.Name, player.CurrentPosition.x, player.CurrentPosition.y, player.CurrentPosition.z, player.Pitch)) --debug
                scoreDescentRateControl(player)
                scoreSpeedIASControl(player)
                player.ScoreSummary = string.format("%s\n\nFINAL GRADE: %s | %.2f pts out of 100", player.ScoreSummary, determineGrade(player.Score), player.Score)
                if scoreSummaryDisplayTime > 0 then
                    trigger.action.outSoundForUnit(player.UnitID, notificationSound)
                    trigger.action.outTextForUnit(player.UnitID, player.ScoreSummary, scoreSummaryDisplayTime)
                end
                if otherPlayerScoreDisplayTime > 0 then
                    trigger.action.outText(string.format("%s recovery grade on %s: %s (%.2f pts)", player.Name, assignedCarrier.UnitName, determineGrade(player.Score), player.Score), otherPlayerScoreDisplayTime)
                end
                env.info("--------------------------------------------------------------------------------------------------------------------")
                env.info(string.format("SCORE SUMMARY FOR %s:\n%s", player.Name, player.ScoreSummary))
                env.info("--------------------------------------------------------------------------------------------------------------------")
                env.info("Removed " .. player.Name .. " from list")
                table.remove(players, idx)
            end
        end
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--periodically check for new players that have entered an intial TZ behind a carrier
local function checkForNewPlayers()

    --remove the player from the list if they are not active, not alive, or not human controlled
    local function removePlayer(playersTable, unitName)
        for idx, player in ipairs(playersTable) do
            if player.UnitName == unitName then
                env.info(string.format("%s removed from list because they are no longer active, alive, or human controlled.", (player.Unit and player.Unit:getName()) or player.UnitName))
                table.remove(playersTable, idx)
                break
            end
        end
    end

    --printDebug("Checking for new players...")
    --Set up a slower interval to update player data if there are no players in the landing pattern to save on performance
    --Once a player is detected in the landing pattern, the player data will be updated more frequently via the updatePlayerData function to ensure accuracy of the data used for scoring
    if #players == 0 then
        timer.scheduleFunction(checkForNewPlayers, {}, timer.getTime() + refreshRateCheckForNewPlayers)
    else
        timer.scheduleFunction(checkForNewPlayers, {}, timer.getTime() + refreshRateUpdatePlayerData)
    end

    local playerUnitNames = mist.makeUnitTable( { '[all][plane]' } ) --returns a table of all player unit names in the mission
    for _, unitName in ipairs(playerUnitNames) do
        --printDebug(string.format("Checking player unit: %s", unitName))

        --check to see if the player already has an entry in the players table
        local playerExists = false --initialization        
        for idx, player in ipairs(players) do
            --printDebug(string.format("Checking player %s against unit name %s", player.UnitName, unitName))
            if player.Unit and player.UnitName == unitName then

                --player already found active in the script
                playerExists = true

                if not (player.Unit:isExist() and player.Unit:isActive() and player.Unit:getLife() > 1) then
                    removePlayer(players, unitName)
                    break
                end

                --check distance to the carrier to see if the player is outside the airspace and remove them from the list, else do nothing
                --first, find the carrier assigned to the player
                local carrierPos = {x=0,y=0,z=0} --initialization
                local assignedCarrier
                for _, carrier in ipairs(carriers) do
                    if player.CarrierAssigned == carrier.UnitName then
                        carrierPos = carrier.CurrentPosition
                        assignedCarrier = carrier
                        break
                    end
                end

                --remove the player from the list if they are outside the airspace radius or above the ceiling
                local distanceToCarrier = calculateDistance2D(player.Unit:getPoint(), carrierPos)
                if distanceToCarrier > (airspaceRadius * 1852) or player.Unit:getPoint().y > (airspaceCeiling * .3048) then
                    env.info(string.format("%s removed from list because they are %.2f meters from %s at altitude %.2f, which is outside the airspace", player.Name, distanceToCarrier, player.CarrierAssigned, player.Unit:getPoint().y))
                    table.remove(players, idx)
                    break
                end

                --check if the player has returned inside the intial TZ after leaving it and remove them from the list if so, else do nothing
                if not player.InsideInitialTZ and isInsideInitialTZ(player, assignedCarrier) then
                    env.info(string.format("%s removed from list because they have returned to the initial TZ of %s for another attempt", player.Name, player.CarrierAssigned))
                    table.remove(players, idx)
                    break
                end

                break
            end
        end

        --player not found in the list, so create entry for them if they have entered the initial TZ
        if not playerExists then
            --printDebug(string.format("%s not found in active player list, checking if they have entered initial TZ...", unitName))
            local playerUnit = Unit.getByName(unitName)
            if playerUnit then --make sure it exists
                if playerUnit:getPlayerName() and playerUnit:isActive() and playerUnit:getLife() > 1 then --make sure it's human controlled, active, and alive
                --env.info(string.format("%s is human controlled, active, and alive. Checking distance to initial TZ...", unitName)) --debug
                    local playerPos = playerUnit:getPoint()
                    for idx, carrier in ipairs(carriers) do
                        --printDebug(string.format("Checking distance from %s to initial TZ of %s...", unitName, carrier.UnitName))
                        --printDebug(string.format("Player position: x=%.2f, y=%.2f, z=%.2f", playerPos.x, playerPos.y, playerPos.z))
                        --printDebug(string.format("Initial TZ position: x=%.2f, y=%.2f, z=%.2f",  carrier.InitialTZPosition.x, carrier.InitialTZPosition.y, carrier.InitialTZPosition.z))

                        --check position relative to each carrier's initial TZ
                        local distanceToInitialTZ = calculateDistance2D(playerPos, carrier.InitialTZPosition)
                        --printDebug(string.format("Distance from %s to initial TZ of %s: %.2f feet, altitude: %.2f feet", unitName, carrier.UnitName, distanceToInitialTZ/.3048, playerPos.y/.3048))
                        if distanceToInitialTZ < (initialTZRadius * .3048) and playerPos.y <= (airspaceCeiling * .3048) and playerPos.y > (carrier.Geometry.deckHeight + 30) * .3048 then
                            local newPlayer = Player:New(playerUnit, carrier)
                            local hdgDelta = math.abs(headingDelta(newPlayer.MagneticHeading, carrier.MagneticCourse))
                            --printDebug(string.format("Heading delta %.2f degrees", hdgDelta))
                            if hdgDelta < 30 and newPlayer.SpeedIAS < 180 then --use this to help filter players who are just flying near the carrier from being added to the list if they are not actually trying to land
                                newPlayer.InsideInitialTZ = true
                                table.insert(players, newPlayer)
                                env.info(string.format("%s entered initial TZ for %s", playerUnit:getName(), carrier.UnitName))
                                break
                            end
                        end
                    end
                else
                    --playerUnit was found in this list, but is not active, alive, or human controlled
                    removePlayer(players, unitName)
                end
            else
                --playerUnit does not exist
                removePlayer(players, unitName)
            end
        end
    end

    if #players > 0 then
        updatePlayerData()
    else
        --env.info("No active players in the landing pattern") --debug
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--get fleet groups that are part of the overall fleet but do not have carriers that will turn into the wind
local function updateFleetGroups()
    --printDebug("Updating fleet groups...")
    fleetGroups = {}
    local blueShipGroups = coalition.getGroups(coalition.side.BLUE, Group.Category.SHIP)
    local redShipGroups = coalition.getGroups(coalition.side.RED, Group.Category.SHIP)
    local allShipGroups = {blueShipGroups, redShipGroups}

    --printDebug("Found " .. #blueShipGroups .. " blue ship groups and " .. #redShipGroups .. " red ship groups")

    for _, shipGroups in ipairs(allShipGroups) do
        for _, groupObj in ipairs(shipGroups) do
            local hasOverridableCarrier = true --assume true at start

            for _, groupNameToExclude in ipairs(excludeGroupNames) do
                if groupObj:getName() == groupNameToExclude then
                    hasOverridableCarrier = false
                    break
                end
            end

            --if the group has not been excluded by name, check if it contains at least one carrier that is not excluded by unit name
            if hasOverridableCarrier then
                hasOverridableCarrier = false --will assume false again until we find one
                local unitObjs = groupObj:getUnits()

                --search thru each ship unit inside the group
                for _, unitObj in ipairs(unitObjs) do

                    --determine if the unit is a carrier
                    for _, typeName in ipairs(carrierTypes) do
                        if unitObj:getTypeName() == typeName then
                            hasOverridableCarrier = true --this carrier could be a potential candidate, so this flag is true for now

                            --check if the carrier unit is in the list of units to exclude
                            for _, unitNameToExclude in ipairs(excludeUnitNames) do
                                if unitObj:getName() == unitNameToExclude then
                                    hasOverridableCarrier = false
                                    break
                                end
                            end
                        end
                    end
                end
            end

            --add the group to the fleetGroups table if it does not contain any overridable carriers
            if not hasOverridableCarrier then
                table.insert(fleetGroups, groupObj)
                --printDebug("Added group " .. groupObj:getName() .. " to fleetGroups list") --debug
            else
                --printDebug("Skipped group " .. groupObj:getName() .. " because it contains overridable carriers") --debug
            end
        end
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--periodically check for new carriers that may have spawned in the mission and add them to the carriers table
local function checkForNewCarriers()
    printDebug("Checking for new carriers...")
    timer.scheduleFunction(checkForNewCarriers, {}, timer.getTime() + refreshRateCheckForNewCarriers)

    local shipUnitNames = mist.makeUnitTable( { '[all][ship]' } ) --returns a table of all player unit names in the mission
    printDebug(string.format("Found %d ship units in the mission", #shipUnitNames))
    for _, unitName in ipairs(shipUnitNames) do
        local shipUnit = Unit.getByName(unitName)
        printDebug(string.format("Checking ship unit: %s", unitName))
        if shipUnit then
            for _, typeName in ipairs(carrierTypes) do
                printDebug(string.format("Checking unit %s of type %s against carrier type %s", shipUnit:getName(), shipUnit:getTypeName(), typeName))
                if shipUnit:isActive() and shipUnit:getTypeName() == typeName then
                    printDebug(string.format("Found a match for carrier type %s: %s", typeName, shipUnit:getName()))

                    local exists = false
                    for _, carrier in ipairs(carriers) do
                        if carrier.UnitName == shipUnit:getName() then
                            exists = true
                            printDebug(string.format("%s already exists in the carriers list", shipUnit:getName()))
                            break
                        end
                    end

                    if not exists then
                        --check if this unit is in the excludeUnitNames table or if its group is in the excludeGroupNames table
                        local excludeUnit = false
                        for _, excludedName in ipairs(excludeUnitNames) do
                            if shipUnit:getName() == excludedName then
                                excludeUnit = true
                                break
                            end
                        end

                        local shipGroup = shipUnit:getGroup()
                        local excludeGroup = false
                        if shipGroup then
                            for _, excludedGroupName in ipairs(excludeGroupNames) do
                                if shipGroup:getName() == excludedGroupName then
                                    excludeGroup = true
                                    break
                                end
                            end
                        end

                        if excludeUnit or excludeGroup then
                            printDebug("Skipping carrier " .. shipUnit:getName() .. " because it is in the exclude list")
                            break
                        else                        
                            --check if in a new group...
                            local groupName = shipGroup:getName()
                            if not carrierGroups[groupName] then
                                carrierGroups[groupName] = {mist.utils.deepCopy(shipGroup)}
                                carrierGroups[groupName].RouteOverride = false
                                env.info("Found new carrier group: " .. groupName .. " and added to carrierGroups list")

                                --find the closest group from the fleetGroups table that this carrier group should follow, if there is one
                                local closestGroup = nil
                                local closestDistance = nil
                                local carrierGroupPos = shipGroup:getUnit(1):getPoint()
                                for _, fleetGroupObj in ipairs(fleetGroups) do
                                    local fleetGroupPos = fleetGroupObj:getUnit(1):getPoint()
                                    local dx = carrierGroupPos.x - fleetGroupPos.x
                                    local dz = carrierGroupPos.z - fleetGroupPos.z
                                    local distance = math.sqrt(dx^2 + dz^2) --meters
                                    if not closestDistance or distance < closestDistance then
                                        closestDistance = distance
                                        closestGroup = fleetGroupObj
                                    end
                                end
                                if closestGroup and closestDistance < fleetDetectDistance * 1852 then
                                    carrierGroups[groupName].GroupToFollow = mist.utils.deepCopy(closestGroup)
                                    env.info("Carrier group " .. groupName .. " will follow fleet group " .. closestGroup:getName())
                                end
                            end

                            printDebug(string.format("%s does not exist in the carriers list, adding it now", shipUnit:getName()))
                            local newCV = CV:new(shipUnit)
                            table.insert(carriers, newCV)
                            env.info("Found carrier: " .. shipUnit:getName() .. " and added to list")
                        end
                        break
                    end
                end
            end
        end
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--turn the carrier into the wind
local function turnCarrierIntoWind(carrier)

    local newTrueHeading
    local newSteeringOffset = steeringOffset + math.random(steeringOffsetTolerance*-10, steeringOffsetTolerance*10)/10

    if carrier.LocalWindSpeed > 1 then
        newTrueHeading = degToRad(carrier.LocalWindDirectionFrom + newSteeringOffset)
    else
        newTrueHeading = degToRad(carrier.TrueCourse) --if there is no wind, just continue straight ahead
    end

    --get the desired WOD
    local desiredWOD = carrierTargetWOD
    if randomWOD then
        --perform a sanity check to make sure user enter hi and low values correctly. If not then switch them.
        if WODLow > WODHi then
            local tempWOD = WODHi
            WODHi = WODLow
            WODLow = tempWOD
        end
        desiredWOD = math.random(WODLow, WODHi)
    end

    local newSpeed = (desiredWOD * 0.514444) - (carrier.LocalWindSpeed * math.cos(degToRad(newSteeringOffset))) --m/s
    if newSpeed < 1 then newSpeed = 1 end --this ensure that the boat keeps moving, even if the wind is stronger than the target WOD

    local newRoute = {
        --the first waypoint of the overridden route is the carrier's current position
        {
            x = carrier.CurrentPosition.x,
            y = carrier.CurrentPosition.z,
            speed = newSpeed,
            action = "Turning Point",
            type = "Turning Point",
            form = "Turning Point",
            alt = 0,
            alt_type = "BARO",
        },
        --the second waypoint is 100 km upwind, which is sufficient for a couple hours of travel, more than enough before the carrier will resume original course
        {
            x = carrier.CurrentPosition.x + math.cos(newTrueHeading)*100000,
            y = carrier.CurrentPosition.z + math.sin(newTrueHeading)*100000,
            speed = newSpeed,
            action = "Turning Point",
            type = "Turning Point",
            form = "Turning Point",
            alt = 0,
            alt_type = "BARO",
        },
    }

    mist.goRoute(carrier.GroupName, newRoute)
    carrierGroups[carrier.GroupName].RouteOverride = true

    --get the altimeter setting
    local seaLevelPosition = {x = carrier.CurrentPosition.x, y = 0, z = carrier.CurrentPosition.z}
    local T, P = atmosphere.getTemperatureAndPressure(seaLevelPosition) --Kelvin, Pascals

    --convert Pascals to inHg for altimeter setting
    local altimeterSetting = P * 0.0002953 --1 Pa = 0.0002953 inHg

    local NewMagneticHeading = radToDeg(newTrueHeading + mist.getNorthCorrection(carrier.CurrentPosition)) --degrees

    --display the BRC, always 3 digits with a leading zero
    trigger.action.outText(string.format("%s is turning into the wind.\nExpect final BRC %03d. Altimeter: %.2f inHg", carrier.GroupName, NewMagneticHeading, altimeterSetting), 30)
    trigger.action.outSound(notificationSound)
    env.info(string.format("%s is turning into the wind. Expect final BRC %03d. Altimeter: %.2f inHg", carrier.GroupName, NewMagneticHeading, altimeterSetting))
end
------------------------------------------------------------------------------------------------------------------------------------------------
--Sequence the carrier to the next waypoint so that whenever course is resumed, the first waypoint in the route will be the next waypoint the carrier was supposed to reach before the turn into the wind
local function sequenceWaypoints(carrier)

    if #carrier.ReorderedRoute > 1 then --no sense in running this function if there is not more than 1 waypoint to sort
        --check distance to the current waypoint...
        local distanceToWP = math.sqrt((carrier.CurrentPosition.x-carrier.ReorderedRoute[1].x)^2 + (carrier.CurrentPosition.z-carrier.ReorderedRoute[1].y)^2)
        distanceToWP = distanceToWP / 1852 --convert meters to nautical miles

        --if close to the next WP, reorder the QP route so that upon resume, carrier goes to the previous next WP
        if distanceToWP < 1 then --nautical miles
            local tempCopy = carrier.ReorderedRoute[1]
            table.remove(carrier.ReorderedRoute, 1)
            table.insert(carrier.ReorderedRoute, tempCopy)
            mist.goRoute(carrier.GroupName, carrier.ReorderedRoute) --start moving to the next WP
            --do not assign RouteOverride here, we only want to mark the route as overridden when the carrier actually turns into the wind
        end
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--have the carrier resume its original waypoint plan
local function resumeCarrierOriginalCourse(carrier)
    mist.goRoute(carrier.GroupName, carrier.ReorderedRoute)
    carrierGroups[carrier.GroupName].RouteOverride = false
end
------------------------------------------------------------------------------------------------------------------------------------------------
--make the carrier group follow its fleet
local function followFleet(carrier)
    local fleetGroupObj = carrierGroups[carrier.GroupName].GroupToFollow

    local unitsInGroup = fleetGroupObj:getUnits()
    local fleetLeadUnitNumber = 0
    for i=1, #unitsInGroup do
        if unitsInGroup[i]:isActive() and unitsInGroup[i]:getLife() > 1 then
            fleetLeadUnitNumber = i
            break
        end
    end

    if fleetLeadUnitNumber > 0 then
        local fleetPosition = fleetGroupObj:getUnit(fleetLeadUnitNumber):getPoint()
        local fleetSpeed = fleetGroupObj:getUnit(fleetLeadUnitNumber):getVelocity()
        local carrierGroupObj = carrier.GroupObj
        local carrierPosition = carrierGroupObj:getUnit(1):getPoint()
        fleetSpeed = math.sqrt(fleetSpeed.x^2 + fleetSpeed.y^2 + fleetSpeed.z^2) --m/s
        --printDebug(string.format("Carrier: %s fleet speed: %.2f knots", carrier.GroupName, fleetSpeed*1.94384))
        local fleetTrueHeading = radToDeg(mist.getHeading(fleetGroupObj:getUnit(fleetLeadUnitNumber),true))
        --printDebug(string.format("Carrier: %s fleet heading: %.2f degrees", carrier.GroupName, fleetTrueHeading))
        local carrierTrueCourse = carrier.TrueCourse
        --printDebug(string.format("Carrier: %s carrier heading: %.2f degrees", carrier.GroupName, carrierTrueCourse))
        local rendevousTime = 10 --minutes

        --project a point 10 minutes ahead of the fleet along its current heading based on its speed so the carrier can aim for that projected position rather than the fleet's current position
        rendevousTime = rendevousTime * 60 --10 minutes in seconds
        local distanceAhead = fleetSpeed * rendevousTime --meters
        local projectedX = fleetPosition.x + distanceAhead * math.cos(degToRad(fleetTrueHeading)) --meters
        local projectedZ = fleetPosition.z + distanceAhead * math.sin(degToRad(fleetTrueHeading)) --meters
        --printDebug(string.format("Carrier: %s fleet projected position in %.2f minutes: X=%.2f, Z=%.2f", carrier.GroupName, rendevousTime/60, projectedX, projectedZ))

        --now apply the orginal longitudinal and lateral offsets to this projected point so the carrier maintains its relative position to the fleet as it moves toward the projected point
        local targetX = projectedX + carrier.OriginalLongitudinalOffsetFromFleet * .3048 * math.cos(degToRad(fleetTrueHeading)) - carrier.OriginalLateralOffsetFromFleet * .3048 * math.sin(degToRad(fleetTrueHeading))
        local targetZ = projectedZ + carrier.OriginalLongitudinalOffsetFromFleet * .3048 * math.sin(degToRad(fleetTrueHeading)) + carrier.OriginalLateralOffsetFromFleet * .3048 * math.cos(degToRad(fleetTrueHeading))
        --printDebug(string.format("Carrier: %s projected intercept point: X=%.2f, Z=%.2f", carrier.GroupName, targetX, targetZ))

        --compute the required carrier speed to hit the target point in the allotted rendevous time
        local deltaX = targetX - carrierPosition.x
        local deltaZ = targetZ - carrierPosition.z
        local distanceToTarget = math.sqrt(deltaX^2 + deltaZ^2)
        --printDebug(string.format("Carrier: %s distance to projected intercept point: %.2f meters", carrier.GroupName, distanceToTarget))
        local requiredCarrierSpeed = distanceToTarget / rendevousTime --meters per second
        if requiredCarrierSpeed < 1 then requiredCarrierSpeed = 1 end --minimum speed

        --make a route for the carrier
        local interceptRoute = {
            {
                x = carrierPosition.x,
                y = carrierPosition.z,
                speed = requiredCarrierSpeed,
                action = "Turning Point",
                type = "Turning Point",
                form = "Turning Point",
                alt = 0,
                alt_type = "BARO",
            },
            {
                x = targetX,
                y = targetZ,
                speed = requiredCarrierSpeed,
                action = "Turning Point",
                type = "Turning Point",
                form = "Turning Point",
                alt = 0,
                alt_type = "BARO",
            },
        }
        mist.goRoute(carrier.GroupName, interceptRoute)
        --printDebug(string.format("Carrier: %s intercept route issued with speed %.2f knots", carrier.GroupName, requiredCarrierSpeed*1.94384))

        carrierGroups[carrier.GroupName].RouteOverride = false --while technically this is an override, we don't consider that here because override means we are locked upwind

    else
        env.info(string.format("Carrier: %s cannot follow fleet because there are no active units in the fleet group", carrier.GroupName))
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
--update the data for each carrier in the carriers table, and remove any carriers that are no longer active or have been destroyed
function updateCarrierData()
    --printDebug("Updating carrier data...")

    --Set up a slower interval to update carrier data if there are no players in the landing pattern to save on performance
    --Once a player is detected in the landing pattern, the carrier data will be updated more frequently via the updatePlayerData function to ensure accuracy of the data used for scoring
    if #players == 0 then
        timer.scheduleFunction(updateCarrierData, {}, timer.getTime() + refreshRateUpdateCarrierData)
    else
        timer.scheduleFunction(updateCarrierData, {}, timer.getTime() + refreshRateCheckForNewPlayers)
    end

    for idx, carrier in ipairs(carriers) do
        if carrier.Unit and carrier.Unit:isActive() and carrier.Unit:getLife() > 1 then
            --carrier is active and alive, update its data
            --printDebug("Updating data for Carrier: " .. carrier.UnitName)

            carrier.PreviousPosition = {x=carrier.CurrentPosition.x, y=carrier.CurrentPosition.y, z=carrier.CurrentPosition.z}
            carrier.CurrentPosition = carrier.Unit:getPoint()
            carrier.TrueCourse = calculateTrueBearing(carrier.PreviousPosition, carrier.CurrentPosition)
            carrier.MagneticCourse = (carrier.TrueCourse + radToDeg(mist.getNorthCorrection(carrier.CurrentPosition)) + 360) % 360
            carrier.MagneticHeading = radToDeg(mist.getHeading(carrier.Unit))
            carrier.TrueHeading = radToDeg(mist.getHeading(carrier.Unit, true))

            --printDebug(string.format("getNorthCorrection at %s position: %.2f", carrier.UnitName, radToDeg(mist.getNorthCorrection(carrier.CurrentPosition))))
            local unitSpeed = carrier.Unit:getVelocity()            
			carrier.Speed = math.sqrt(unitSpeed.x^2 + unitSpeed.y^2 + unitSpeed.z^2)
            --printDebug(string.format("MagneticCourse: %.2f, TrueCourse: %.2f, Speed: %.2f m/s", carrier.MagneticCourse, carrier.TrueCourse, carrier.Speed))

            local windSpeed = atmosphere.getWind({x = carrier.CurrentPosition.x, y = 30, z = carrier.CurrentPosition.z}) --vec3 velocity vector 30m above the carrier's current position.
            --printDebug(string.format("Wind speed vector at carrier position: x=%.4f, y=%.4f, z=%.4f", windSpeed.x, windSpeed.y, windSpeed.z))
            carrier.LocalWindSpeed = math.sqrt(windSpeed.x^2 + windSpeed.z^2) --m/s (ignoring vertical wind component, y)
            carrier.LocalWindDirectionFrom = radToDeg(math.atan2(windSpeed.z, windSpeed.x) + math.pi) --degrees from north
            --printDebug(string.format("WindSpeed: %.2f m/s, WindDirectionFrom: %.2f", carrier.LocalWindSpeed, carrier.LocalWindDirectionFrom))

            calculateWOD(carrier)

            carrier.InitialTZPosition = {
                x = carrier.CurrentPosition.x + ((initialTZDistanceStarboard+carrier.Geometry.starboardDistance) * .3048) * math.sin(math.rad(-carrier.TrueCourse)) - ((initialTZDistanceBehindCarrier - carrier.Geometry.bowDistance + carrier.Geometry.length) * .3048) * math.cos(math.rad(-carrier.TrueCourse)), --N/S coordinate
                y = 0, --altitude is not used for anything, but entry is required for the Vec3
                z = carrier.CurrentPosition.z + ((initialTZDistanceStarboard+carrier.Geometry.starboardDistance) * .3048) * math.cos(math.rad(-carrier.TrueCourse)) + ((initialTZDistanceBehindCarrier - carrier.Geometry.bowDistance + carrier.Geometry.length) * .3048) * math.sin(math.rad(-carrier.TrueCourse)), --E/W coordinate
            }

            --automatically turn the carrier into the wind when a player is nearby
            if carrierAutoTurn then

                --keep track of what the next waypoint is
                if not carrierGroups[carrier.GroupName].GroupToFollow then
                    sequenceWaypoints(carrier)
                end

                --update the count of active human-piloted aircraft in the airspace for this carrier
                carrier.PilotsInAirspace = 0

                local planeUnitNames = mist.makeUnitTable( { '[all][plane]' } ) --returns a table of all player unit names in the mission
                for _, unitName in ipairs(planeUnitNames) do
                    local planeUnit = Unit.getByName(unitName)
                    if planeUnit and aircraftParams[planeUnit:getTypeName()] and planeUnit:isActive() and planeUnit:getLife() > 1 and planeUnit:getCoalition() == carrier.Unit:getCoalition() then
                        local playerPos = planeUnit:getPoint()
                        local dx = playerPos.x - carrier.CurrentPosition.x
                        local dz = playerPos.z - carrier.CurrentPosition.z
                        local distanceNM = math.sqrt(dx^2 + dz^2) / 1852 --convert meters to nautical miles
                        --printDebug(string.format("Distance from %s to %s: %.2f NM, inAir()=%s", planeUnit:getName(), carrier.UnitName, distanceNM, tostring(planeUnit:inAir())))
                        local wingsFoldedArg = planeUnit:getDrawArgumentValue(aircraftParams[planeUnit:getTypeName()].wingFoldArg)
                        printDebug(string.format("Wings folded argument value for %s: %.2f", planeUnit:getName(), wingsFoldedArg))
                        if (planeUnit:inAir() and distanceNM <= airspaceRadius and playerPos.y <= airspaceCeiling * 0.3048) or (not planeUnit:inAir() and distanceNM <= 0.15 and wingsFoldedArg < 0.5) then --the 2nd part of this prevents other nearby carriers in the battle group from responding to a plane spawning not on their deck, but they will respond once the plane gets airborne unless they are in the exclusion list
                            carrier.PilotsInAirspace = carrier.PilotsInAirspace + 1
                        end
                    end
                end
                --printDebug(string.format("Carrier: %s has %d active human-piloted aircraft in its airspace", carrier.UnitName, carrier.PilotsInAirspace))

                --this next if-statement is required to handle a scenario where there is more than one carrier in a group
                if carrierGroups[carrier.GroupName].RouteOverride == true and carrier.PilotsInAirspace == 0 then
                    --if the carrier group has an overridden route and there are no human-piloted aircraft in its airspace, resume its original course

                    --start a 2 minute timer to ensure no one is trying to respawn on the carrier before resuming the original course
                    if not carrierGroups[carrier.GroupName].Timer then
                        carrierGroups[carrier.GroupName].Timer = timer.getTime()
                    end

                    if timer.getTime() - carrierGroups[carrier.GroupName].Timer > 120 then
                        printDebug(string.format("Carrier group %s timer expired, checking now to resume original course", carrier.GroupName))
                        --first, check that no other carriers in the same group still have human-piloted aircraft in their airspace before resuming the original course
                        local anyCarriersInSameGroupHavePilots = false
                        for _, otherCarrier in ipairs(carriers) do
                            if otherCarrier.GroupName == carrier.GroupName and otherCarrier.UnitName ~= carrier.UnitName then
                                if otherCarrier.PilotsInAirspace > 0 then
                                    anyCarriersInSameGroupHavePilots = true
                                    break
                                end
                            end
                        end
                        if not anyCarriersInSameGroupHavePilots then
                            if not carrierGroups[carrier.GroupName].GroupToFollow then
                                resumeCarrierOriginalCourse(carrier)
                            else
                                followFleet(carrier)
                            end
                            carrierGroups[carrier.GroupName].Timer = nil
                        end
                    else
                        printDebug(string.format("Carrier group %s timer has not yet expired, maintaining upwind course for now", carrier.GroupName))
                    end

                elseif carrierGroups[carrier.GroupName].RouteOverride == false and carrier.PilotsInAirspace > 0 then
                    --if the carrier does not currently have an overridden route and there are human-piloted aircraft in its airspace, override its route to move upwind
                    turnCarrierIntoWind(carrier)
                elseif carrierGroups[carrier.GroupName].RouteOverride == false and carrierGroups[carrier.GroupName].GroupToFollow then
                    followFleet(carrier)
                end
            end
        else
            --remove inactive or destroyed carriers from the list                        
            table.remove(carriers, idx)
            env.info("Removed carrier: " .. carrier.UnitName .. " from list") --debug
        end
    end
end
------------------------------------------------------------------------------------------------------------------------------------------------
updateFleetGroups()
checkForNewCarriers()
timer.scheduleFunction(updateCarrierData, {}, timer.getTime() + 0.3)
timer.scheduleFunction(checkForNewPlayers, {}, timer.getTime() + 0.6)

env.info("GTFreeFlyer's WWII Recovery script v" .. versionNumber .. " loaded successfully")
trigger.action.outText("GTFreeFlyer's WWII Recovery script v" .. versionNumber .. " loaded successfully", 10)