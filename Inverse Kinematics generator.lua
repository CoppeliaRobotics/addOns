local sim = require 'sim-2'

require 'functional'

local jointGroup = require 'addOns.jointGroup'

function sysCall_info()
    return {autoStart = false, menu = 'Kinematics\nInverse kinematics generator...'}
end

function sysCall_init()
    simUI = require 'simUI'
    simIK = require 'simIK-2'
    ui = simUI.create(
             [[<ui title="Inverse Kinematics generator" closeable="true" on-close="onClose" layout="vbox" modal="true">
        <label word-wrap="true" text="This addon generates a script for solving inverse kinematics for the given tip/target/params. The script will be placed in an 'IK' script object child of the robot model. Choose the params below and click 'Generate'." />
        <group flat="true" content-margins="0,0,0,0" layout="form">
            <label text="Robot model:" />
            <combobox id="${ui_comboRobotModel}" on-change="onModelChanged" />
            <label text="Robot base:" />
            <combobox id="${ui_comboRobotBase}" on-change="updateUi" />
            <label text="Robot tip:" />
            <combobox id="${ui_comboRobotTip}" on-change="updateUi" />
            <label text="Robot target:" />
            <combobox id="${ui_comboRobotTarget}" on-change="updateUi" />
            <label text="Joint group:" />
            <group flat="true" content-margins="0,0,0,0" layout="vbox">
                <combobox id="${ui_comboJointGroup}" on-change="updateUi" />
                <label text="(leave empty to use all joints in the tip-target chain)" />
            </group>
            <label text="Constraints:" />
            <group flat="true" content-margins="0,0,0,0" layout="form">
                <label text="Position:" />
                <group flat="true" content-margins="0,0,0,0" layout="hbox">
                    <checkbox id="${ui_chkConstraintX}" text="X" checked="true" on-change="updateUi" />
                    <checkbox id="${ui_chkConstraintY}" text="Y" checked="true" on-change="updateUi" />
                    <checkbox id="${ui_chkConstraintZ}" text="Z" checked="true" on-change="updateUi" />
                </group>
                <label text="Orientation:" />
                <group flat="true" content-margins="0,0,0,0" layout="hbox">
                    <checkbox id="${ui_chkConstraintAB}" text="Alpha+Beta" checked="true" on-change="updateUi" />
                    <checkbox id="${ui_chkConstraintG}" text="Gamma" checked="true" on-change="updateUi" />
                </group>
            </group>
            <label text="Solver:" />
            <group flat="true" content-margins="0,0,0,0" layout="vbox">
                <group flat="true" content-margins="0,0,0,0" layout="form">
                    <label text="Max. iterations:" />
                    <spinbox id="${ui_spinMaxIterations}" minimum="1" maximum="1000" value="10" on-change="updateUi" />
                    <label text="Damping factor:" />
                    <spinbox id="${ui_spinDampingFactor}" minimum="0" maximum="10" value="0.1" step="0.01" on-change="updateUi" />
                </group>
                <checkbox id="${ui_chkOutputErrors}" text="Output errors" checked="false" on-change="updateUi" />
            </group>
            <label text="Handling:" />
            <group flat="true" content-margins="0,0,0,0" layout="vbox">
                <checkbox id="${ui_chkEnabled}" text="Enabled" checked="true" on-change="updateUi" />
                <checkbox id="${ui_chkHandleInSimulation}" text="During simulation" checked="true" on-change="updateUi" />
                <checkbox id="${ui_chkHandleInNonSimulation}" text="When not simulating" checked="true" on-change="updateUi" />
            </group>
            <label text="Script:" />
            <group flat="true" content-margins="0,0,0,0" layout="vbox">
                <checkbox id="${ui_chkGenIKVars}" text="IK variables (ikBase, ikTip, ikTarget, ...)" on-change="updateUi" />
            </group>
            <label text="" />
            <button id="${ui_btnGenerate}" text="Generate" on-click="generate" />
        </group>
    </ui>]]
         )
    updateUi()
    local sel = sim.scene.selection
    if #sel == 1 then
        local idx = table.find(comboRobotModel, sel[1])
        if idx then simUI.setComboboxSelectedIndex(ui, ui_comboRobotModel, idx - 1, false) end
    end
end

function sysCall_nonSimulation()
    if leaveNow then return {cmd = 'cleanup'} end
end

function sysCall_cleanup()
    if ui then
        simUI.destroy(ui);
        ui = nil
    end
end

function onModelChanged()
    updateUi()
    local robotModel = getRobotModel()
    local needsUpdateUi = false
    if robotModel then
        -- make some reasonable guesses:

        -- select base = robot model
        local idx = table.find(comboRobotBase, robotModel)
        if idx then
            simUI.setComboboxSelectedIndex(ui, ui_comboRobotBase, idx - 1)
            needsUpdateUi = true
        end

        -- find 'tip'/'target' within model:
        for _, prefix in ipairs{'', 'ik', 'arm'} do
            local cap = prefix == '' and identity or string.capitalize
            local tip = robotModel:getObject('./' .. prefix .. cap 'tip', {noError = true})
            local target = robotModel:getObject('./' .. prefix .. cap 'target', {noError = true})
            if tip and target then
                local tip_idx = table.find(comboRobotTip, tip)
                if tip_idx then
                    simUI.setComboboxSelectedIndex(ui, ui_comboRobotTip, tip_idx - 1)
                    needsUpdateUi = true
                end
                local target_idx = table.find(comboRobotTarget, target)
                if target_idx then
                    simUI.setComboboxSelectedIndex(ui, ui_comboRobotTarget, target_idx - 1)
                    needsUpdateUi = true
                end
                break
            end
        end

        simUI.setComboboxSelectedIndex(ui, ui_comboJointGroup, -1)

        if needsUpdateUi then updateUi() end
    end
end

function getRobotModel()
    if comboRobotModel then
        return comboRobotModel[1 + simUI.getComboboxSelectedIndex(ui, ui_comboRobotModel)]
    end
end

function populateComboRobotModel()
    local oldRobotModel, idx = getRobotModel(), 0
    local comboRobotModelName = {}
    comboRobotModel = {}
    for i, obj in ipairs(sim.scene.objects) do
        if obj.modelBase then
            table.insert(comboRobotModelName, obj.name)
            table.insert(comboRobotModel, obj)
            if obj == oldRobotModel then idx = #comboRobotModel end
        end
    end
    simUI.setComboboxItems(ui, ui_comboRobotModel, comboRobotModelName, idx - 1)
end

function getRobotBase()
    if comboRobotBase then
        return comboRobotBase[1 + simUI.getComboboxSelectedIndex(ui, ui_comboRobotBase)]
    end
end

function populateComboRobotBase()
    local robotModel = getRobotModel()
    local oldRobotBase, idx = getRobotBase(), 0
    local comboRobotBaseName = {}
    comboRobotBase = {}
    if robotModel then
        for i, obj in ipairs(robotModel.tree) do
            table.insert(comboRobotBaseName, obj:getName{mode = 'printPath'})
            table.insert(comboRobotBase, obj)
            if obj == oldRobotBase then idx = #comboRobotBase end
        end
    end
    simUI.setComboboxItems(ui, ui_comboRobotBase, comboRobotBaseName, idx - 1)
end

function getRobotTip()
    if comboRobotTip then
        return comboRobotTip[1 + simUI.getComboboxSelectedIndex(ui, ui_comboRobotTip)]
    end
end

function populateComboRobotTip()
    local robotModel = getRobotModel()
    local oldRobotTip, idx = getRobotTip(), 0
    local comboRobotTipName = {}
    comboRobotTip = {}
    if robotModel then
        for i, obj in ipairs(robotModel.tree) do
            table.insert(comboRobotTipName, obj:getName{mode = 'printPath'})
            table.insert(comboRobotTip, obj)
            if obj == oldRobotTip then idx = #comboRobotTip end
        end
    end
    simUI.setComboboxItems(ui, ui_comboRobotTip, comboRobotTipName, idx - 1)
end

function getRobotTarget()
    if comboRobotTarget then
        return comboRobotTarget[1 + simUI.getComboboxSelectedIndex(ui, ui_comboRobotTarget)]
    end
end

function populateComboRobotTarget()
    local robotModel = getRobotModel()
    local oldRobotTarget, idx = getRobotTarget(), 0
    local comboRobotTargetName = {}
    comboRobotTarget = {}
    if robotModel then
        for i, obj in ipairs(robotModel.tree) do
            table.insert(comboRobotTargetName, obj:getName{mode = 'printPath'})
            table.insert(comboRobotTarget, obj)
            if obj == oldRobotTarget then idx = #comboRobotTarget end
        end
    end
    simUI.setComboboxItems(ui, ui_comboRobotTarget, comboRobotTargetName, idx - 1)
end

function getJointGroup()
    if comboJointGroup then
        return comboJointGroup[1 + simUI.getComboboxSelectedIndex(ui, ui_comboJointGroup)]
    end
end

function populateComboJointGroup()
    local robotModel = getRobotModel()
    local oldJointGroup, idx = getJointGroup(), 0
    local comboJointGroupName = {}
    comboJointGroup = {}
    if robotModel then
        for _, obj in ipairs(jointGroup.getJointGroups(robotModel)) do
            table.insert(comboJointGroupName, obj.name)
            table.insert(comboJointGroup, obj)
            if obj == oldJointGroup then idx = #comboJointGroup end
        end
    end
    simUI.setComboboxItems(ui, ui_comboJointGroup, comboJointGroupName, idx - 1)
end

function getConstraints()
    return 0 + (simUI.getCheckboxValue(ui, ui_chkConstraintX) > 0 and simIK.constraint.x or 0) +
               (simUI.getCheckboxValue(ui, ui_chkConstraintY) > 0 and simIK.constraint.y or 0) +
               (simUI.getCheckboxValue(ui, ui_chkConstraintZ) > 0 and simIK.constraint.z or 0) +
               (simUI.getCheckboxValue(ui, ui_chkConstraintAB) > 0 and simIK.constraint.alphaBeta or 0) +
               (simUI.getCheckboxValue(ui, ui_chkConstraintG) > 0 and simIK.constraint.gamma or 0)
end

function updateUi()
    populateComboRobotModel()
    populateComboRobotBase()
    populateComboRobotTip()
    populateComboRobotTarget()
    populateComboJointGroup()
    simUI.setEnabled(
        ui, ui_btnGenerate,
        not not (getRobotModel() and getRobotBase() and getRobotTip() and
            getRobotTarget() and getConstraints() ~= 0)
    )
end

function onClose()
    leaveNow = true
end

function generate()
    local robotModel = getRobotModel()
    local simBase = getRobotBase()
    local simTip = getRobotTip()
    local simTarget = getRobotTarget()
    local jointGroup = getJointGroup()
    local existingIK = robotModel:getObject('./IK', {noError = true})
    if existingIK then
        if simUI.msgbox_result.ok ~= simUI.msgBox(
            simUI.msgbox_type.warning, simUI.msgbox_buttons.okcancel, 'IK already exists',
            'The specified model already contains an \'IK\' object. By proceeding, it will be replaced!'
        ) then return end
        if simUI.msgbox_result.yes ~= simUI.msgBox(
            simUI.msgbox_type.question, simUI.msgbox_buttons.yesno, 'Confirm object removal',
            'Are you sure you want to remove object ' .. existingIK:getName{mode = 'fullPath'} .. '?'
        ) then return end
        existingIK:remove()
    end
    local dampingFactor = simUI.getSpinboxValue(ui, ui_spinDampingFactor)
    local maxIterations = simUI.getSpinboxValue(ui, ui_spinMaxIterations)
    local enabled = simUI.getCheckboxValue(ui, ui_chkEnabled) > 0
    local handleInSim = simUI.getCheckboxValue(ui, ui_chkHandleInSimulation) > 0
    local handleInNonSim = simUI.getCheckboxValue(ui, ui_chkHandleInNonSimulation) > 0
    local outputErrors = simUI.getCheckboxValue(ui, ui_chkOutputErrors) > 0
    local genIKVars = simUI.getCheckboxValue(ui, ui_chkGenIKVars) > 0

    local scriptText = ''
    local function appendLine(...)
        scriptText = scriptText .. string.format(...) .. '\n'
    end

    appendLine("sim = require 'sim-2'")
    appendLine("simIK = require 'simIK-2'")
    appendLine("")
    appendLine("function sysCall_init()")
    appendLine("    self = sim.self:getObject '.'")
    appendLine("")
    appendLine("    simBase = self.refs.ikBase[1]")
    appendLine("    simTip = self.refs.ikTip[1]")
    appendLine("    simTarget = self.refs.ikTarget[1]")
    appendLine("    jointGroup = (self.refs.jointGroup or {})[1]")
    appendLine("    if jointGroup then")
    appendLine("        simJoints = jointGroup.script:callFunction 'getJoints'")
    appendLine("    end")
    appendLine("")
    appendLine("    handleWhenSimulationRunning = %s", handleInSim)
    appendLine("    handleWhenSimulationStopped = %s", handleInNonSim)
    local constraintsVar = {}
    local constraints = getConstraints()
    local r = ''
    for _, i in ipairs {
        {'simIK.constraint.pose', simIK.constraint.pose},
        {'simIK.constraint.position', simIK.constraint.position},
        {'simIK.constraint.orientation', simIK.constraint.orientation},
        {'simIK.constraint.x', simIK.constraint.x},
        {'simIK.constraint.y', simIK.constraint.y},
        {'simIK.constraint.z', simIK.constraint.z},
        {'simIK.constraint.alphaBeta', simIK.constraint.alphaBeta},
        {'simIK.constraint.gamma', simIK.constraint.gamma},
    } do
        local name, value = table.unpack(i)
        if (constraints & value) == value then
            constraints = constraints & ~value
            table.insert(constraintsVar, name)
        end
    end
    constraintsVar = table.join(constraintsVar, ' | ')
    if constraintsVar == '' then
        constraintsVar = '0'
    end
    appendLine("    ik = simIK.IK()")
    appendLine("    ikGroup = ik:createGroup{")
    appendLine("        enabled = %s,", enabled)
    appendLine("        damping = %f,", dampingFactor)
    appendLine("        maxIterations = %d,", maxIterations)
    appendLine("        method = '%s',", dampingFactor > 0 and 'dampedLeastSquares' or 'pseudoInverse')
    appendLine("    }")
    appendLine("    constraints = %s", constraintsVar)
    appendLine("    ikElement = ikGroup:addElementFromScene(simBase, simTip, simTarget, constraints)")
    appendLine("")
    appendLine("    if jointGroup then")
    appendLine("        -- disable joints not part of the joint group")
    appendLine("        ikJoints = {}")
    appendLine("        for i, ikJoint in ipairs(ikElement.joints) do")
    appendLine("            if table.find(simJoints.handle, ikJoint.sceneObjectHandle) then")
    appendLine("                table.insert(ikJoints, ikJoint)")
    appendLine("            else")
    appendLine("                ikJoint.passive = true")
    appendLine("            end")
    appendLine("        end")
    appendLine("    else")
    appendLine("        ikJoints = ikElement.joints")
    appendLine("    end")
    if genIKVars then
        appendLine("")
        appendLine("    ikBase = ik.objectMap[simBase]")
        appendLine("    ikTip = ik.objectMap[simTip]")
        appendLine("    ikTarget = ik.objectMap[simTarget]")
    end
    appendLine("end")

    appendLine("")
    appendLine("function sysCall_actuation()")
    appendLine("    if ikGroup.enabled and handleWhenSimulationRunning then handleIk() end")
    appendLine("end")

    appendLine("")
    appendLine("function sysCall_nonSimulation()")
    appendLine("    if ikGroup.enabled and handleWhenSimulationStopped then handleIk() end")
    appendLine("end")

    appendLine("")
    appendLine("function sysCall_cleanup()")
    appendLine("    ik:remove()")
    appendLine("end")

    appendLine("")
    appendLine("function handleIk()")
    appendLine("    local success, flags, precision = ik:solve{syncWorlds = true, debug = 0}")
    if outputErrors then
        appendLine("    if not success then")
        appendLine("        sim.app:logError('IK failed: ' .. flags)")
        appendLine("    end")
    end
    appendLine("end")

    appendLine("")
    appendLine("function getEnvironment()")
    appendLine("    return ik")
    appendLine("end")

    appendLine("")
    appendLine("function getGroup()")
    appendLine("    return ikGroup")
    appendLine("end")

    appendLine("")
    appendLine("function getElement()")
    appendLine("    return ikElement")
    appendLine("end")

    appendLine("")
    appendLine("function getBase()")
    appendLine("    return simBase")
    appendLine("end")

    appendLine("")
    appendLine("function getTip()")
    appendLine("    return simTip")
    appendLine("end")

    appendLine("")
    appendLine("function getTarget()")
    appendLine("    return simTarget")
    appendLine("end")

    appendLine("")
    appendLine("function getIkJoints()")
    appendLine("    return ikJoints")
    appendLine("end")

    appendLine("")
    appendLine("function getIkConfig()")
    appendLine("    return map(function(ikJoint) return ikJoint.jointPosition end, getIkJoints())")
    appendLine("end")

    appendLine("")
    appendLine("function setIkConfig(cfg)")
    appendLine("    for i, ikJoint in ipairs(getIkJoints()) do ikJoint.jointPosition = cfg[i] end")
    appendLine("end")

    if genIKVars then
        appendLine("")
        appendLine("function getIkBase()")
        appendLine("    return ikBase")
        appendLine("end")

        appendLine("")
        appendLine("function getIkTip()")
        appendLine("    return ikTip")
        appendLine("end")

        appendLine("")
        appendLine("function getIkTarget()")
        appendLine("    return ikTarget")
        appendLine("end")
    end

    appendLine("")
    appendLine("function getEnabled()")
    appendLine("    return ikGroup.enabled")
    appendLine("end")

    appendLine("")
    appendLine("function setEnabled(b)")
    appendLine("    ikGroup.enabled = not not b")
    appendLine("end")

    appendLine("")
    appendLine("function getHandleWhenSimulationRunning()")
    appendLine("    return handleWhenSimulationRunning")
    appendLine("end")

    appendLine("")
    appendLine("function setHandleWhenSimulationRunning(b)")
    appendLine("    handleWhenSimulationRunning = not not b")
    appendLine("end")

    appendLine("")
    appendLine("function getHandleWhenSimulationStopped()")
    appendLine("    return handleWhenSimulationStopped")
    appendLine("end")

    appendLine("")
    appendLine("function setHandleWhenSimulationStopped(b)")
    appendLine("    handleWhenSimulationStopped = not not b")
    appendLine("end")

    appendLine("")
    appendLine("function mapToIk(simHandle)")
    appendLine("    return ik.objectMap[simHandle]")
    appendLine("end")

    appendLine("")
    appendLine("function mapToSim(ikHandle)")
    appendLine("    return simHandleMap[ikHandle]")
    appendLine("end")

    local ikScript = sim.scene:createObject{
        type = 'scriptObject',
        ['scriptObject.type'] = 'customization',
        language = 'lua',
        name = 'IK',
        parent = robotModel,
        pose = {0, 0, 0, 0, 0, 0, 1},
        layer = 0,
        ['mov.optionsFlags'] = 0,
        code = scriptText,
    }
    ikScript.refs.ikBase = {simBase}
    ikScript.refs.ikTip = {simTip}
    ikScript.refs.ikTarget = {simTarget}
    ikScript.refs.jointGroup = {jointGroup}

    simTip.customData.ikTip = true
    simTarget.customData.ikTarget = true

    sim.scene:announceChange()

    leaveNow = true
end
