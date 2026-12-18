add_executable(SideraSideLab WIN32 EXCLUDE_FROM_ALL main.cpp side_room.cpp side_room.h check.cpp)
target_link_libraries(SideraSideLab PRIVATE sidera_client_model Qt6::Quick Qt6::QuickControls2)
add_dependencies(SideraSideLab SideraEngine)
