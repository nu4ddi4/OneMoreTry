class_name TryUpdater
extends Node

signal changed

const REPOSITORY := "nu4ddi4/OneMoreTry"
const LATEST_URL := "https://api.github.com/repos/" + REPOSITORY + "/releases/latest"
const BETA_URL := "https://api.github.com/repos/" + REPOSITORY + "/releases?per_page=100"
const DOWNLOAD_BASE := "https://github.com/" + REPOSITORY + "/releases/download/"
const RELEASES_PAGE := "https://github.com/" + REPOSITORY + "/releases"
const STABLE_MANIFEST_URL := RELEASES_PAGE + "/latest/download/OneMoreTry-update.json"
const MAX_PACKAGE_SIZE := 256 * 1024 * 1024
const CACHE_DIR := "user://updates"
enum State { IDLE, CHECKING, CURRENT, AVAILABLE, DOWNLOADING, READY, APPLYING, FAILED }

var state := State.IDLE
var message := "업데이트"
var current_version: String = ProjectSettings.get_setting("application/config/version", "0.0.0")
var release: Dictionary = {}
var package_path := ""
var request: HTTPRequest
var retry_timer: Timer
var request_url := ""
var request_headers := PackedStringArray()
var request_retried := false
var checking_manifest := false
var progress_clock := 0.0
var channel: String = ProjectSettings.get_setting("application/config/release_channel", "stable")
var automatic_download := false
var automatic_updates := true
var previous_apply_failed := false
var settings_path: String

func _init(test_mode: bool = false) -> void:
	settings_path = "user://test_update_settings.cfg" if test_mode else "user://update_settings.cfg"

func _ready() -> void:
	var settings := ConfigFile.new()
	if settings.load(settings_path) == OK:
		var saved = settings.get_value("updates", "channel", channel)
		if saved in ["stable", "beta"]:
			channel = saved
		var automatic = settings.get_value("updates", "automatic", true)
		if automatic is bool: automatic_updates = automatic
	read_apply_result()
	request = HTTPRequest.new()
	request.use_threads = true
	request.max_redirects = 5
	add_child(request)
	request.request_completed.connect(_completed)
	retry_timer = Timer.new()
	retry_timer.one_shot = true
	retry_timer.timeout.connect(send_request)
	add_child(retry_timer)

static func version_parts(value: String) -> PackedInt64Array:
	var pattern := RegEx.new()
	pattern.compile("^(0|[1-9][0-9]{0,8})\\.(0|[1-9][0-9]{0,8})\\.(0|[1-9][0-9]{0,8})(-beta)?$")
	var found := pattern.search(value)
	if found == null:
		return PackedInt64Array()
	return PackedInt64Array([int(found.get_string(1)), int(found.get_string(2)), int(found.get_string(3)), 0 if value.ends_with("-beta") else 1])

static func is_newer(candidate: String, installed: String) -> bool:
	var next := version_parts(candidate)
	var previous := version_parts(installed)
	if next.is_empty() or previous.is_empty():
		return false
	for i in 4:
		if next[i] != previous[i]:
			return next[i] > previous[i]
	return false

static func release_version(data: Variant, selected_channel: String) -> String:
	if selected_channel not in ["stable", "beta"] or not data is Dictionary or data.get("draft") != false or data.get("prerelease") != (selected_channel == "beta"):
		return ""
	var tag = data.get("tag_name")
	if not tag is String or not tag.begins_with("v") or version_parts(tag.substr(1)).is_empty() or tag.ends_with("-beta") != (selected_channel == "beta"):
		return ""
	return tag.substr(1)

static func newest_version(data: Variant, selected_channel: String) -> String:
	var best := ""
	var entries: Array = data if data is Array else [data]
	for entry in entries:
		var candidate := release_version(entry, selected_channel)
		if not candidate.is_empty() and (best.is_empty() or is_newer(candidate, best)):
			best = candidate
	return best

static func select_release(data: Variant, installed: String, selected_channel: String = "stable") -> Dictionary:
	if data is Array:
		var best: Dictionary = {}
		for entry in data:
			var candidate := select_release(entry, installed, selected_channel)
			if not candidate.is_empty() and (best.is_empty() or is_newer(candidate.version, best.version)):
				best = candidate
		return best
	var version := release_version(data, selected_channel)
	if not is_newer(version, installed):
		return {}
	var tag := "v" + version
	var filename: String = "OneMoreTry-%s-Windows-x64.zip" % tag
	var assets = data.get("assets")
	if not assets is Array:
		return {}
	for asset in assets:
		if not asset is Dictionary or asset.get("name") != filename:
			continue
		var digest = asset.get("digest")
		var byte_count = asset.get("size")
		if not digest is String or not digest.begins_with("sha256:"):
			continue
		var checksum: String = digest.substr(7).to_lower()
		if checksum.length() != 64 or not checksum.is_valid_hex_number():
			continue
		if not (byte_count is int or byte_count is float) or byte_count < 1 or byte_count > MAX_PACKAGE_SIZE or byte_count != int(byte_count):
			continue
		# Construct the URL ourselves. Release metadata cannot redirect us to another repository.
		return {"version": tag.substr(1), "filename": filename, "sha256": checksum, "size": int(byte_count), "url": DOWNLOAD_BASE + tag + "/" + filename}
	return {}

func feed_url() -> String:
	return BETA_URL if channel == "beta" else LATEST_URL

func stable_manifest_url() -> String:
	return STABLE_MANIFEST_URL

func releases_page() -> String:
	return RELEASES_PAGE if channel == "beta" else RELEASES_PAGE + "/latest"

func set_channel(value: String) -> bool:
	if value not in ["stable", "beta"]:
		return false
	if state == State.APPLYING: return false
	var settings := ConfigFile.new()
	settings.load(settings_path)
	settings.set_value("updates", "channel", value)
	settings.set_value("updates", "automatic", automatic_updates)
	if settings.save(settings_path) != OK:
		request.cancel_request()
		fail("설정을 저장하지 못했습니다.")
		return false
	request.cancel_request()
	retry_timer.stop()
	remove_partial()
	release.clear()
	package_path = ""
	request.download_file = ""
	channel = value
	set_status(State.IDLE, "업데이트")
	return true

func set_status(next: State, value: String) -> void:
	state = next
	message = value
	changed.emit()

func check_for_updates() -> void:
	if state in [State.CHECKING, State.DOWNLOADING, State.READY, State.APPLYING]:
		return
	release.clear()
	request_metadata(channel == "stable")

func request_metadata(use_manifest: bool) -> void:
	checking_manifest = use_manifest
	request.download_file = ""
	request.body_size_limit = 64 * 1024 if use_manifest else 16 * 1024 * 1024
	request.timeout = 8 if use_manifest else 15
	request_url = stable_manifest_url() if use_manifest else feed_url()
	request_headers = PackedStringArray(["User-Agent: OneMoreTry/" + current_version])
	if not use_manifest:
		request_headers.append_array(["Accept: application/vnd.github+json", "X-GitHub-Api-Version: 2022-11-28"])
	request_retried = false
	set_status(State.CHECKING, "업데이트 확인 중")
	send_request()

func download_update() -> void:
	if state != State.AVAILABLE:
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR)) != OK:
		fail("파일을 저장하지 못했습니다. 저장 공간을 확인해 주세요.")
		return
	package_path = CACHE_DIR.path_join(release.filename)
	remove_partial()
	if verify_package(package_path):
		mark_ready()
		return
	request.download_file = package_path + ".part"
	request.body_size_limit = release.size
	request.timeout = 300
	request_url = release.url
	request_headers = PackedStringArray(["User-Agent: OneMoreTry/" + current_version])
	request_retried = false
	set_status(State.DOWNLOADING, "다운로드 중")
	send_request()

func send_request() -> void:
	if state not in [State.CHECKING, State.DOWNLOADING]:
		return
	if request.request(request_url, request_headers) != OK:
		if state == State.CHECKING and checking_manifest:
			request_metadata(false)
		else:
			fail("업데이트 요청을 시작하지 못했습니다.")

func _process(delta: float) -> void:
	if state != State.DOWNLOADING or not retry_timer.is_stopped():
		return
	progress_clock += delta
	if progress_clock >= 0.2:
		progress_clock = 0
		message = "다운로드 %d%%" % clampi(int(100.0 * request.get_downloaded_bytes() / release.size), 0, 100)
		changed.emit()

func _completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if state not in [State.CHECKING, State.DOWNLOADING]:
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		if state == State.CHECKING and checking_manifest:
			request_metadata(false)
			return
		var transient := response_code in [408, 500, 502, 503, 504] or (response_code in [0, 200] and result in [HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE, HTTPRequest.RESULT_TIMEOUT])
		if transient and not request_retried and not request_url.is_empty():
			request_retried = true
			remove_partial()
			retry_timer.start(2.0)
			set_status(state, "연결이 끊겨 다시 시도하는 중")
			return
		if state == State.CHECKING and response_code == 404:
			set_status(State.CURRENT, "업데이트가 없습니다.")
		else:
			var phase := "업데이트 확인 실패" if state == State.CHECKING else "업데이트 다운로드 실패"
			fail("%s (%s)" % [phase, request_error(result, response_code)])
		return
	if state == State.CHECKING:
		var parser := JSON.new()
		var parse_error := parser.parse(body.get_string_from_utf8())
		var data = parser.data if parse_error == OK else null
		if (channel == "stable" and release_version(data, channel).is_empty()) or (channel == "beta" and not data is Array):
			if checking_manifest:
				request_metadata(false)
			else:
				fail("업데이트 정보를 읽지 못했습니다.")
			return
		release = select_release(data, current_version, channel)
		if not release.is_empty():
			set_status(State.AVAILABLE, "v%s 업데이트" % release.version)
			if automatic_download:
				download_update()
		elif is_newer(newest_version(data, channel), current_version):
			if checking_manifest:
				request_metadata(false)
			else:
				fail("업데이트 파일 정보를 찾지 못했습니다.")
		else:
			set_status(State.CURRENT, "업데이트가 없습니다. (v%s)" % current_version)
		return
	if not verify_package(package_path + ".part"):
		fail("파일이 손상되었습니다. 다시 다운로드해 주세요.")
		return
	if FileAccess.file_exists(package_path) and DirAccess.remove_absolute(ProjectSettings.globalize_path(package_path)) != OK:
		fail("파일을 저장하지 못했습니다.")
		return
	var error := DirAccess.rename_absolute(ProjectSettings.globalize_path(package_path + ".part"), ProjectSettings.globalize_path(package_path))
	if error != OK:
		fail("파일을 저장하지 못했습니다.")
		return
	mark_ready()

static func request_error(result: int, response_code: int) -> String:
	if response_code > 0 and response_code != 200:
		return "HTTP %d" % response_code
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE: return "DNS 조회 실패"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: return "보안 연결 실패"
		HTTPRequest.RESULT_TIMEOUT: return "응답 시간 초과"
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED, HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH: return "파일 크기 불일치"
		HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR: return "파일 저장 실패"
		_: return "연결 오류 %d" % result

func mark_ready() -> void:
	set_status(State.READY, "v%s 업데이트 준비 완료\n적용 후 다시 시작합니다." % release.version)

func verify_package(path: String) -> bool:
	if release.is_empty():
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var size := file.get_length()
	file.close()
	return size == release.size and FileAccess.get_sha256(path) == release.sha256

func set_automatic_updates(value: bool) -> bool:
	if state == State.APPLYING: return false
	var settings := ConfigFile.new()
	settings.load(settings_path)
	settings.set_value("updates", "channel", channel)
	settings.set_value("updates", "automatic", value)
	if settings.save(settings_path) != OK:
		request.cancel_request()
		fail("설정을 저장하지 못했습니다.")
		return false
	automatic_updates = value
	automatic_download = value
	if not value: cancel()
	changed.emit()
	return true

func read_apply_result() -> void:
	var result_path := "user://updates/apply-result.json" if not settings_path.contains("test_") else "user://test-apply-result.json"
	if not FileAccess.file_exists(result_path): return
	var result = JSON.parse_string(FileAccess.get_file_as_string(result_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(result_path))
	if result is Dictionary and result.get("success") == false:
		previous_apply_failed = true
		state = State.FAILED
		message = "업데이트를 적용하지 못했습니다. 다시 시도해 주세요."

func acknowledge_restart() -> void:
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--update-ready-token="): continue
		var token := argument.trim_prefix("--update-ready-token=")
		if token.length() != 32 or not token.is_valid_hex_number(): continue
		var marker_path := CACHE_DIR.path_join("ready-" + token)
		var partial_path := marker_path + ".tmp"
		var marker := FileAccess.open(partial_path, FileAccess.WRITE)
		if marker == null: continue
		marker.store_string(current_version)
		marker.flush()
		var error := marker.get_error()
		marker.close()
		if error != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(partial_path), ProjectSettings.globalize_path(marker_path)) != OK:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(partial_path))

func prepare_apply() -> String:
	if state != State.READY or not verify_package(package_path):
		fail("파일이 변경되었습니다. 다시 다운로드해 주세요.")
		return ""
	var install_dir := OS.get_executable_path().get_base_dir()
	var helper := install_dir.path_join("OneMoreTry.Update.exe")
	if not FileAccess.file_exists(helper) or not FileAccess.file_exists(install_dir.path_join("update-manifest.json")):
		fail("업데이트 도구가 없습니다. 최신 버전을 다시 설치해 주세요.")
		return ""
	var job_dir := ProjectSettings.globalize_path(CACHE_DIR.path_join("apply-" + str(OS.get_process_id()) + "-" + str(Time.get_ticks_usec())))
	if DirAccess.make_dir_recursive_absolute(job_dir) != OK or DirAccess.copy_absolute(helper,job_dir.path_join("OneMoreTry.Update.exe")) != OK:
		fail("업데이트를 준비하지 못했습니다. 저장 공간을 확인해 주세요.")
		return ""
	var handoff := FileAccess.open(job_dir.path_join("handoff.json"),FileAccess.WRITE)
	if handoff == null:
		fail("업데이트를 준비하지 못했습니다.")
		return ""
	handoff.store_string(JSON.stringify({"install_dir":install_dir,"package_path":ProjectSettings.globalize_path(package_path),"current_version":current_version,"version":release.version,"channel":channel,"sha256":release.sha256,"size":release.size,"parent_pid":OS.get_process_id(),"restart_arguments":[]}))
	handoff.flush()
	var error := handoff.get_error()
	handoff.close()
	if error != OK:
		fail("업데이트를 준비하지 못했습니다.")
		return ""
	return job_dir

func launch_apply() -> bool:
	if state != State.READY or OS.get_name() != "Windows": return false
	var job_dir := prepare_apply()
	if job_dir.is_empty(): return false
	if OS.create_process(job_dir.path_join("OneMoreTry.Update.exe"),[job_dir.path_join("handoff.json")]) <= 0:
		fail("업데이트를 시작하지 못했습니다.")
		return false
	set_status(State.APPLYING,"업데이트 적용 중")
	return true

func cancel() -> void:
	if state not in [State.CHECKING, State.DOWNLOADING]:
		return
	request.cancel_request()
	retry_timer.stop()
	remove_partial()
	set_status(State.IDLE, "취소했습니다.")

func remove_partial() -> void:
	if not package_path.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(package_path + ".part"))

func fail(value: String) -> void:
	retry_timer.stop()
	remove_partial()
	set_status(State.FAILED, value)

func _exit_tree() -> void:
	if request:
		request.cancel_request()
	remove_partial()
