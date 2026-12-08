local sim = require 'sim-2'
local jointGroup = require 'addOns.jointGroup'
local simUI
local simOMPL

function sysCall_info()
    return {autoStart = false, menu = 'Kinematics\nMotion planning generator...'}
end

function sysCall_init()
    simUI = require 'simUI'
    simOMPL = require 'simOMPL'
    ui = simUI.create[[
    <ui title="Motion Planning generator" closeable="true" on-close="onClose" layout="vbox" modal="true">
        <label word-wrap="true" text="This addon generates a script for solving motion planning tasks for the given robot. The script will be placed in a 'Motion Planning' object under the robot model. Choose the params below and click 'Generate'." />
        <group flat="true" content-margins="0,0,0,0" layout="form">
            <label text="Robot model:" />
            <combobox id="${ui_comboRobotModel}" on-change="onModelChanged" />
            <label text="Algorithm:" />
            <combobox id="${ui_comboAlgorithm}" on-change="updateUi" />
            <label text="Planning time:" />
            <spinbox id="${ui_spinPlanningTime}" minimum="1" maximum="60" value="10" step="1" suffix="s" on-change="updateUi" />
            <label text="Joint group:" />
            <combobox id="${ui_comboJointGroup}" on-change="updateUi" />
            <label text="" />
            <button id="${ui_btnGenerate}" text="Generate" on-click="generate" />
        </group>
    </ui>
    ]]
    updateUi()
    local sel = sim.scene.selection
    if #sel == 1 then
        local idx = table.find(comboRobotModel, sel[1])
        if idx then simUI.setComboboxSelectedIndex(ui, ui_comboRobotModel, idx - 1, false) end
    end
    local idxAlgo = table.find(algorithm, simOMPL.Algorithm.PRM)
    simUI.setComboboxSelectedIndex(ui, ui_comboAlgorithm, idxAlgo - 1, false)
end

function sysCall_nonSimulation()
    if leaveNow then return {cmd = 'cleanup'} end
end

function sysCall_cleanup()
    if ui then
        simUI.destroy(ui)
        ui = nil
    end
end

function onModelChanged()
    updateUi()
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

function getAlgorithm()
    if algorithm then return algorithm[1 + simUI.getComboboxSelectedIndex(ui, ui_comboAlgorithm)] end
end

function getAlgorithmName()
    if algorithmName then
        return algorithmName[1 + simUI.getComboboxSelectedIndex(ui, ui_comboAlgorithm)]
    end
end

function populateComboAlgorithm()
    local robotModel = getRobotModel()
    local oldAlgorithm, idx = getAlgorithm(), 0
    algorithmName = {}
    algorithm = {}
    for n, v in pairs(simOMPL.Algorithm) do
        table.insert(algorithmName, n)
        table.insert(algorithm, v)
        if v == oldAlgorithm then idx = #algorithm end
    end
    simUI.setComboboxItems(ui, ui_comboAlgorithm, algorithmName, idx - 1)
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

function updateUi()
    populateComboRobotModel()
    populateComboAlgorithm()
    populateComboJointGroup()
    simUI.setEnabled(
        ui, ui_btnGenerate,
        not not (getRobotModel() and getAlgorithm() and getJointGroup())
    )
end

function onClose()
    leaveNow = true
end

function generate()
    local robotModel = getRobotModel()
    local algorithmName = getAlgorithmName()
    local jointGroup = getJointGroup()
    local existingMotionPlanning = robotModel:getObject('./MotionPlanning', {noError = true})
    if existingMotionPlanning then
        if simUI.msgbox_result.ok ~= simUI.msgBox(
            simUI.msgbox_type.warning, simUI.msgbox_buttons.okcancel,
            'MotionPlanning already exists',
            'The specified model already contains a \'MotionPlanning\' object. By proceeding, it will be replaced!'
        ) then return end
        if simUI.msgbox_result.yes ~= simUI.msgBox(
            simUI.msgbox_type.question, simUI.msgbox_buttons.yesno,
            'Confirm object removal',
            'Are you sure you want to remove object ' ..  existingMotionPlanning:getName{mode = 'fullPath'} .. '?'
        ) then return end
        existingMotionPlanning:remove()
    end

    local scriptText = ''
    local function appendLine(...)
        scriptText = scriptText .. string.format(...) .. '\n'
    end
    appendLine("sim = require 'sim-2'")
    appendLine("simOMPL = require 'simOMPL'")
    appendLine("robotConfigPath = require 'models.robotConfigPath-4'")
    appendLine("")
    appendLine("function sysCall_init()")
    appendLine("    self = sim.self:getObject '.'")
    appendLine("    model = self:getObject '::'")
    appendLine("    jointGroup = self.refs.jointGroup[1]")
    appendLine("    joints = jointGroup.script:callFunction 'getJoints'")
    appendLine("")
    appendLine("    robotCollection = sim.scene:createObject{type = 'collection'}")
    appendLine("    robotCollection:addItem(model, {mode = 'tree'})")
    appendLine("")
    appendLine("    startState = self:getObject('./StartState').script:getFunctions()")
    appendLine("    goalState = self:getObject('./GoalState').script:getFunctions()")
    appendLine("")
    appendLine("    task = simOMPL.createTask 'main'")
    appendLine("")
    appendLine("    -- wrap simOMPL.* functions with task argument:")
    appendLine("    for k, v in pairs(simOMPL) do")
    appendLine("        if type(v) == 'function' and not _G[k] then")
    appendLine("            _G[k] = function(...) return simOMPL[k](task, ...) end")
    appendLine("        end")
    appendLine("    end")
    appendLine("")
    appendLine("    setStateSpaceForJoints(joints.handle, {1, 1, 1})")
    appendLine("    setCollisionPairs({robotCollection.handle, sim.handle.all})")
    appendLine("    setAlgorithm(simOMPL.Algorithm.%s)", algorithmName)
    appendLine("end")
    appendLine("")
    appendLine("function sysCall_cleanup()")
    appendLine("    destroyTask()")
    appendLine("end")
    appendLine("")
    appendLine("function sysCall_userConfig()")
    appendLine("    simUI = require 'simUI'")
    appendLine("    if simUI.msgbox_result.yes ~= simUI.msgBox(simUI.msgbox_type.question, simUI.msgbox_buttons.yesno, 'OMPL', 'Compute new path?') then return end")
    appendLine('    local ui = simUI.create[[<ui closeable="false" modal="true" title="">')
    appendLine('        <label text="Please wait..." />')
    appendLine("    </ui>]]")
    appendLine("    compute()")
    appendLine("    simUI.destroy(ui)")
    appendLine("end")
    appendLine("")
    appendLine("function compute()")
    appendLine("    local m = require 'matrix-2'")
    appendLine("    local Matrix = m.Matrix")
    appendLine("    local Vector = m.Vector")
    appendLine("    setStartState(startState:getConfig())")
    appendLine("    setGoalState(goalState:getConfig())")
    appendLine("    setup()")
    appendLine("    solved, path = simOMPL.compute(task, 10)")
    appendLine("    path = Matrix(-1, getStateSpaceDimension(), path)")
    appendLine('%s', "    printf('solved: %s (%s)', solved, hasApproximateSolution() and 'approximate' or 'exact')")
    appendLine('%s', "    printf('path: %d states', #path)")
    appendLine("    if solved then")
    appendLine("        robotConfigPath.create(path, model, jointGroup)")
    appendLine("    end")
    appendLine("end")

    local motionPlanningScript = sim.scene:createObject{
        type = 'scriptObject',
        ['scriptObject.type'] = 'customization',
        code = scriptText,
        modelBase = true,
        name = 'MotionPlanning',
        parent = robotModel,
        pose = {0, 0, 0, 0, 0, 0, 1},
        layer = 0,
        ['mov.optionsFlags'] = 0,
    }
    motionPlanningScript.refs.jointGroup = {jointGroup}

    local startStateScript = sim.scene:createObject{
        type = 'scriptObject',
        ['scriptObject.type'] = 'customization',
        code = [[sim = require 'sim-2'
model = sim.self:getObject '::'
require 'models.robotConfig_customization-4'
]],
        name = 'StartState',
        parent = motionPlanningScript,
        pose = {0, 0, 0, 0, 0, 0, 1},
        layer = 0,
        ['mov.optionsFlags'] = 0,
    }
    startStateScript.refs.jointGroup = {jointGroup}

    local goalStateScript = sim.scene:createObject{
        type = 'scriptObject',
        ['scriptObject.type'] = 'customization',
        code = [[sim = require 'sim-2'
model = sim.self:getObject'::'
color = {0, 1, 0}
require 'models.robotConfig_customization-4'
]],
        name = 'GoalState',
        parent = motionPlanningScript,
        pose = {0, 0, 0, 0, 0, 0, 1},
        layer = 0,
        ['mov.optionsFlags'] = 0,
    }
    goalStateScript.refs.jointGroup = {jointGroup}

    sim.scene:announceChange()

    leaveNow = true
end
