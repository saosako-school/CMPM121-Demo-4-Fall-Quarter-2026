extends "res://tests/test_case.gd"

var ideal_level1: PackedStringArray = [
	"########################",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"########################"
]
var ideal_level2: PackedStringArray = [
	"########################",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#     #####  #####     #",
	"#     #          #     #",
	"#     #          #     #",
	"#     #          #     #",
	"#     #          #     #",
	"#                      #",
	"#                      #",
	"#     #          #     #",
	"#     #          #     #",
	"#     #          #     #",
	"#     #          #     #",
	"#     #####  #####     #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"#                      #",
	"########################"
]
var ideal_level3: PackedStringArray = [
	"########################",
	"#  #                #  #",
	"#  #                #  #",
	"#      #        #      #",
	"###    #        #    ###",
	"#      #        #      #",
	"#   #######  #######   #",
	"#     #          #     #",
	"###   #          #   ###",
	"#     #          #     #",
	"#   #######  #######   #",
	"#      #        #      #",
	"#      #        #      #",
	"###   #####  #####   ###",
	"#     #          #     #",
	"#   ###          ###   #",
	"#     #          #     #",
	"###   #####  #####   ###",
	"#       #      #       #",
	"#       #      #       #",
	"#    #            #    #",
	"#    #            #    #",
	"#    #            #    #",
	"########################"
]


func test_file_name_function_returns_all_file_names() -> void:
	var ideal_files: PackedStringArray = [
		"res://levels/level1.txt", "res://levels/level2.txt", "res://levels/level3.txt"
	]
	var actual_files: PackedStringArray = Level.levels_file_names()
	assert_eq(actual_files[0], ideal_files[0])
	assert_eq(actual_files[1], ideal_files[1])
	assert_eq(actual_files[2], ideal_files[2])


func test_array_of_levels_properly_created() -> void:
	var actual_level_array: Array = Level.level_layouts()
	assert_eq(actual_level_array[0], ideal_level1)
	assert_eq(actual_level_array[1], ideal_level2)
	assert_eq(actual_level_array[2], ideal_level3)
