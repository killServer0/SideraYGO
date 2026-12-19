qt_add_executable(sidera_resource_startup_tests
    ../resource_startup_test.cpp ../../src/resource_startup.cpp ../../src/resource_startup.h)
target_link_libraries(sidera_resource_startup_tests PRIVATE
    sidera_client_model Qt6::Quick Qt6::QuickControls2 Qt6::Test)
set(startup_qml_files)
foreach(file ResourceStartup.qml AstralGlass.qml UiButton.qml GlassAction.qml Theme.js)
    set_source_files_properties(../../qml/${file} PROPERTIES QT_RESOURCE_ALIAS ${file})
    list(APPEND startup_qml_files ../../qml/${file})
endforeach()
set_source_files_properties(../../qml/art/sidera-wordmark.png PROPERTIES QT_RESOURCE_ALIAS art/sidera-wordmark.png)
qt_add_qml_module(sidera_resource_startup_tests URI Sidera.Client VERSION 1.0
    OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/Sidera/Client"
    RESOURCES ../../qml/art/sidera-wordmark.png
    QML_FILES ${startup_qml_files})
