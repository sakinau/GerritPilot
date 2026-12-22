# Production target and QML tooling share one directory scope.
# Scanning src/ excludes QA; production QML enters through generated QRC.
qt_add_executable(gerritpilot MANUAL_FINALIZATION
    main.cpp
    taskreporter.h
    projectmanager.cpp
    projectmanager.h
    repoproject.cpp
    repoproject.h
    gerritservice.cpp
    gerritservice.h
    commitcommandbuilder.cpp
    commitcommandbuilder.h
    commitmessageaiservice.cpp
    commitmessageaiservice.h
    commitmessagepolicy.h
    meeglerequirementservice.h
    meeglerequirementservice.cpp
    processrunner.cpp
    processrunner.h
    repositorymodel.cpp
    repositorymodel.h
    repositoryproxymodel.cpp
    repositoryproxymodel.h
    workspacecontroller.cpp
    workspacecontroller.h
    repositoryworkflow.h
    repositorypaths.h
    workingtreeworkflow.h
    workingtreeworkflow.cpp
    synchronizationworkflow.h
    synchronizationworkflow.cpp
    gerritworkflowutils.h
    batchpushworkflow.cpp
    batchpushworkflow.h
    revisionworkflow.cpp
    revisionworkflow.h
    aicommitworkflow.cpp
    aicommitworkflow.h
    hookworkflow.cpp
    hookworkflow.h
    reviewpushworkflow.cpp
    reviewpushworkflow.h
    gitservice.cpp
    gitservice.h
    workspacesettings.h
    repositorywatcher.cpp
    repositorywatcher.h
    gitstatusparser.h
    githistoryparser.h
    gitqueries.h
    repositorycache.h
    discardplan.h
)


set(GERRITPILOT_QML_FILES
    ../qml/App.qml
    ../qml/Theme.qml
    ../qml/pages/WorkspacePage.qml
    ../qml/features/navigation/Sidebar.qml
    ../qml/features/navigation/ProjectSwitcher.qml
    ../qml/features/navigation/RepositoryList.qml
    ../qml/features/navigation/RepositoryRow.qml
    ../qml/features/navigation/BranchList.qml
    ../qml/features/navigation/WorkspaceStatusCard.qml
    ../qml/features/navigation/ProjectManagerDialog.qml
    ../qml/features/overlays/ActionDialogs.qml
    ../qml/features/overlays/BatchPushDialog.qml
    ../qml/features/overlays/BranchPanel.qml
    ../qml/features/overlays/OperationErrorDialog.qml
    ../qml/features/overlays/SettingsPanel.qml
    ../qml/features/repositories/RepositoryDetailPane.qml
    ../qml/features/repositories/RepositoryToolbar.qml
    ../qml/features/repositories/OperationBanner.qml
    ../qml/features/repositories/DiffToolbar.qml
    ../qml/features/repositories/CommandLogPopup.qml
    ../qml/features/repositories/RepositoryConfirmDialogs.qml
    ../qml/features/repositories/ChangesFileList.qml
    ../qml/features/repositories/CommitEditor.qml
    ../qml/features/repositories/AiCommitDialog.qml
    ../qml/features/repositories/MeegleRequirementDialog.qml
    ../qml/features/repositories/MeegleRequirementPage.qml
    ../qml/features/repositories/CommitIssues.js
    ../qml/features/repositories/StashDialog.qml
    ../qml/features/repositories/HistoryPane.qml
    ../qml/components/AppIcon.qml
    ../qml/components/AppDialog.qml
    ../qml/components/AppComboBox.qml
    ../qml/components/AppMenu.qml
    ../qml/components/AppMenuItem.qml
    ../qml/components/AppRadioButton.qml
    ../qml/components/AppSpinBox.qml
    ../qml/components/AppTextField.qml
    ../qml/components/Avatar.qml
    ../qml/components/Badge.qml
    ../qml/components/Banner.qml
    ../qml/components/DiffView.qml
    ../qml/components/DiffParser.js
    ../qml/components/FlatCheckBox.qml
    ../qml/components/FileActionButton.qml
    ../qml/components/FloatingSurface.qml
    ../qml/components/GlassCard.qml
    ../qml/components/Icon.qml
    ../qml/components/Icons.js
    ../qml/components/IconButton.qml
    ../qml/components/InsetGroup.qml
    ../qml/components/InsetRow.qml
    ../qml/components/InsetSeparator.qml
    ../qml/components/IosToggle.qml
    ../qml/components/PrimaryButton.qml
    ../qml/components/CherryPickSkipAction.qml
    ../qml/components/RightScrollBar.qml
    ../qml/components/SearchField.qml
    ../qml/components/SectionHeader.qml
    ../qml/components/SegmentedControl.qml
    ../qml/components/SettingsGroup.qml
    ../qml/components/Spinner.qml
    ../qml/components/SplitHandleBar.qml
    ../qml/components/ToggleChip.qml
)
set(GERRITPILOT_RESOURCE_FILES
    ../qml/assets/gerritpilot.svg
)
foreach(file IN LISTS GERRITPILOT_QML_FILES GERRITPILOT_RESOURCE_FILES)
    string(SUBSTRING "${file}" 3 -1 alias)
    set_source_files_properties(${file} PROPERTIES QT_RESOURCE_ALIAS "${alias}")
endforeach()
set_source_files_properties(../qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(gerritpilot
    URI GerritPilot
    VERSION 1.0
    OUTPUT_DIRECTORY "${PROJECT_BINARY_DIR}/GerritPilot"
    QML_FILES ${GERRITPILOT_QML_FILES}
    RESOURCES ${GERRITPILOT_RESOURCE_FILES}
)

set_target_properties(gerritpilot PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${PROJECT_BINARY_DIR}"
)

# TARGET POST_BUILD must be declared in the target's creation directory.
# Keep Qt Creator's stamp in sync with the actual generated type information.
add_custom_command(TARGET gerritpilot POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E make_directory
        "${PROJECT_BINARY_DIR}/.qt/qmltypes"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${PROJECT_BINARY_DIR}/GerritPilot/gerritpilot.qmltypes"
        "${PROJECT_BINARY_DIR}/.qt/qmltypes/gerritpilot.qmltypes"
    VERBATIM
)

target_include_directories(gerritpilot PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")



target_link_libraries(gerritpilot
    PRIVATE
        Qt6::Quick
        Qt6::QuickControls2
        Qt6::Network
        Qt6::Svg
)

set_target_properties(gerritpilot PROPERTIES
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
    INSTALL_RPATH "$ORIGIN:$ORIGIN/../lib"
)

include(GNUInstallDirs)
# Qt 6.8 supports filtering dynamic deployment plugins via the target API.
# Exclude debugging/profiling services only; keep platform, TLS and image plugins.
qt_import_plugins(gerritpilot EXCLUDE_BY_TYPE qmltooling)
qt_finalize_executable(gerritpilot)
install(TARGETS gerritpilot
    BUNDLE DESTINATION .
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
set(license_dir "${CMAKE_INSTALL_DATADIR}/licenses/GerritPilot")
install(FILES "${PROJECT_SOURCE_DIR}/LICENSE"
    "${PROJECT_SOURCE_DIR}/packaging/ThirdPartyNotices.txt"
    "${PROJECT_SOURCE_DIR}/packaging/LGPL-3.0.txt"
    "${PROJECT_SOURCE_DIR}/packaging/GPL-3.0.txt"
    DESTINATION "${license_dir}")
if(UNIX AND NOT APPLE)
    # The Qt online installer ships binary and source attribution manifests.
    install(DIRECTORY "${Qt6_DIR}/../../../sbom/" DESTINATION "${license_dir}/qt-sbom"
        OPTIONAL FILES_MATCHING PATTERN "*.spdx")
endif()
install(FILES "${PROJECT_SOURCE_DIR}/qml/assets/gerritpilot.svg"
    DESTINATION "${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps")
install(FILES "${PROJECT_SOURCE_DIR}/packaging/gerritpilot.desktop"
    DESTINATION "${CMAKE_INSTALL_DATADIR}/applications")

qt_generate_deploy_qml_app_script(
    TARGET gerritpilot
    OUTPUT_SCRIPT deploy_script
    NO_TRANSLATIONS
    NO_UNSUPPORTED_PLATFORM_ERROR
)
install(SCRIPT ${deploy_script})

if(UNIX AND NOT APPLE)
    configure_file("${PROJECT_SOURCE_DIR}/packaging/PruneQtStyles.cmake.in"
        "${CMAKE_CURRENT_BINARY_DIR}/PruneQtStyles.cmake" @ONLY)
    install(SCRIPT "${CMAKE_CURRENT_BINARY_DIR}/PruneQtStyles.cmake")
endif()
