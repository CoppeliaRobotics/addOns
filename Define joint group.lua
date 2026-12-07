local sim = require 'sim-2'
local simUI

local jointGroup = require 'addOns.jointGroup'

function sysCall_info()
    return {autoStart = false, menu = 'Kinematics\nDefine joint group...'}
end

function sysCall_init()
    simUI = require 'simUI'

    if sim.scene.simulation.state ~= sim.simulationState.stopped then return {cmd = 'cleanup'} end

    -- get selection, expand selected models:
    local sel = {}
    for _, obj in ipairs(sim.scene.selection) do
        if obj.modelBase then
            for _, obj1 in ipairs(obj.tree) do
                table.insert(sel, obj1)
            end
        else
            table.insert(sel, obj)
        end
    end

    -- filter by joints:
    local joints = {}
    for _, obj in ipairs(sel) do
        if obj.type == 'joint' and obj.joint.type ~= 'spherical' then
            table.insert(joints, obj)
        end
    end

    -- at least one joint must be selected:
    if #joints < 1 then
        simUI.msgBox(
            simUI.msgbox_type.critical, simUI.msgbox_buttons.ok, 'No joint selected',
            'Error: no joint selected\n\nTo use this add-on, select some joints then execute the add-on.'
        )
        return {cmd = 'cleanup'}
    end

    local name = ''
    while name == '' do
        name = simUI.inputDialog(
            'JointGroup',
            'Enter a name for the joint group which will contain the following joints:\n\n' ..
            table.join(map(function(obj) return ' - ' .. obj:getName{mode='printPath'} end, table.slice(joints, 1, 10)), '\n') ..
            (#joints > 10 and string.format('\n (and %d more)', #joints - 10) or '') ..
            '\n\nNote: to specify a different set of joints or a different order, select exactly the intended joints.'
        )
    end
    if name == nil then return {cmd = 'cleanup'} end

    local model = joints[#joints]:getObject ':'

    jointGroup.create(model, name, joints)

    sim.scene:announceChange()

    return {cmd = 'cleanup'}
end
