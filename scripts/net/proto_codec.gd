class_name ProtoCodec
extends RefCounted
## A small protobuf codec for GDScript, driven by the very same schema file the Go server is generated from
## (res://proto/eterna.proto). Messages are Dictionaries keyed by field name.
## Supports what the schema is limited to: proto3, int32 uint32 int64 uint64 sint32 bool string bytes,
## nested messages, repeated fields and oneof (flattened: the member that is set is the key that is present).
## encode() skips scalars at their default (as protobuf does); decode() fills every plain field with its default,
## leaves absent message and oneof fields out, and skips field numbers it does not know.

const SCHEMA_PATH := "res://proto/eterna.proto"
const SCALARS := ["int32", "uint32", "int64", "uint64", "sint32", "bool", "string", "bytes"]

static var _shared: ProtoCodec

## name -> {fields: {field_name: {num, type, repeated, oneof}}, by_num: {num: field_name}, oneofs: {name: [field names]}}
var messages: Dictionary = {}


static func shared() -> ProtoCodec:
	if _shared == null:
		_shared = ProtoCodec.new()
		_shared.load_schema(SCHEMA_PATH)
	return _shared


func load_schema(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_error("ProtoCodec: no schema at %s" % path)
		return false
	parse(FileAccess.get_file_as_string(path))
	return not messages.is_empty()


## Reads the text of a .proto file. Only `message` blocks matter; syntax/package/option lines are skipped.
func parse(text: String) -> void:
	messages.clear()
	var tokens := _tokens(text)
	var i := 0
	while i < tokens.size():
		if tokens[i] == "message":
			i = _parse_message(tokens, i + 1)
		else:
			i += 1


static func _tokens(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var i := 0
	var n := text.length()
	while i < n:
		var c := text[i]
		if c == "/" and i + 1 < n and text[i + 1] == "/":
			while i < n and text[i] != "\n":
				i += 1
		elif c == " " or c == "\t" or c == "\n" or c == "\r":
			i += 1
		elif c == "{" or c == "}" or c == ";" or c == "=" or c == "<" or c == ">" or c == ",":
			out.append(c)
			i += 1
		elif c == "\"":
			var j := text.find("\"", i + 1)
			out.append(text.substr(i, j - i + 1))
			i = j + 1
		else:
			var j := i
			while j < n and not text[j] in " \t\n\r{};=<>,\"":
				j += 1
			out.append(text.substr(i, j - i))
			i = j
	return out


## `i` is the token after "message". Returns the index after the closing brace.
func _parse_message(t: PackedStringArray, i: int) -> int:
	var name := t[i]
	i += 2  # name, "{"
	var msg := {"fields": {}, "by_num": {}, "oneofs": {}}
	var oneof := ""
	while i < t.size() and (t[i] != "}" or oneof != ""):
		if t[i] == "}":  # end of a oneof block
			oneof = ""
			i += 1
			continue
		if t[i] == "oneof":
			oneof = t[i + 1]
			msg.oneofs[oneof] = []
			i += 3
			continue
		var repeated := false
		if t[i] == "repeated":
			repeated = true
			i += 1
		var type := t[i]
		var fname := t[i + 1]
		var num := int(t[i + 3])  # type name = num ;
		i += 5
		if type == "map" or type == "float" or type == "double" or type == "fixed32" or type == "fixed64":
			push_error("ProtoCodec: %s.%s uses %s, which this codec does not support" % [name, fname, type])
		msg.fields[fname] = {"num": num, "type": type, "repeated": repeated, "oneof": oneof}
		msg.by_num[num] = fname
		if oneof != "":
			msg.oneofs[oneof].append(fname)
	messages[name] = msg
	return i + 1


# --- encode ------------------------------------------------------------------------------

func encode(message_name: String, data: Dictionary) -> PackedByteArray:
	var buf := PackedByteArray()
	var msg: Dictionary = messages.get(message_name, {})
	if msg.is_empty():
		push_error("ProtoCodec: unknown message %s" % message_name)
		return buf
	var names: Array = msg.fields.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return msg.fields[a].num < msg.fields[b].num)
	for fname: String in names:
		if not data.has(fname):
			continue
		var f: Dictionary = msg.fields[fname]
		var v: Variant = data[fname]
		if f.repeated:
			for item: Variant in v:
				_put_field(buf, f, item, true)
		else:
			_put_field(buf, f, v, f.oneof != "")
	return buf


func _put_field(buf: PackedByteArray, f: Dictionary, v: Variant, always: bool) -> void:
	var num: int = f.num
	var type: String = f.type
	if type in ["int32", "uint32", "int64", "uint64", "bool"]:
		var iv := int(v)
		if iv == 0 and not always:
			return
		_put_varint(buf, num << 3)
		_put_varint(buf, iv)
	elif type == "sint32":
		var sv := int(v)
		if sv == 0 and not always:
			return
		_put_varint(buf, num << 3)
		_put_varint(buf, (sv << 1) ^ (sv >> 31))
	elif type == "string":
		var s := str(v)
		if s == "" and not always:
			return
		_put_varint(buf, (num << 3) | 2)
		var bytes := s.to_utf8_buffer()
		_put_varint(buf, bytes.size())
		buf.append_array(bytes)
	elif type == "bytes":
		var b: PackedByteArray = v
		if b.is_empty() and not always:
			return
		_put_varint(buf, (num << 3) | 2)
		_put_varint(buf, b.size())
		buf.append_array(b)
	else:  # a nested message
		var inner := encode(type, v)
		_put_varint(buf, (num << 3) | 2)
		_put_varint(buf, inner.size())
		buf.append_array(inner)


static func _put_varint(buf: PackedByteArray, value: int) -> void:
	var v := value
	for _i in 10:
		var b := v & 0x7f
		v = (v >> 7) & 0x01ffffffffffffff  # a logical shift: a negative number ends after 10 bytes
		if v != 0:
			buf.append(b | 0x80)
		else:
			buf.append(b)
			return


# --- decode ------------------------------------------------------------------------------

## Decodes one message. An empty dictionary with an "_error" key means the bytes were not valid.
func decode(message_name: String, bytes: PackedByteArray) -> Dictionary:
	var r := _decode_range(message_name, bytes, 0, bytes.size())
	return r


func _decode_range(message_name: String, bytes: PackedByteArray, from: int, to: int) -> Dictionary:
	var msg: Dictionary = messages.get(message_name, {})
	var out := {}
	if msg.is_empty():
		return {"_error": "unknown message %s" % message_name}
	for fname: String in msg.fields:
		var f: Dictionary = msg.fields[fname]
		if f.repeated:
			out[fname] = []
		elif f.oneof == "":
			out[fname] = _default(f.type)
	var pos: Array = [from, false]  # [read position, failed]: an array so helpers can advance it
	while pos[0] < to:
		var key := _get_varint(bytes, pos)
		if pos[1] or pos[0] > to:
			return {"_error": "bad key in %s" % message_name}
		var num := key >> 3
		var wire := key & 7
		var fname: String = msg.by_num.get(num, "")
		var raw: Variant = null
		var span := [0, 0]
		match wire:
			0:
				raw = _get_varint(bytes, pos)
				if pos[1]:
					return {"_error": "truncated varint in %s" % message_name}
			2:
				var length := _get_varint(bytes, pos)
				if pos[1] or length < 0 or pos[0] + length > to:
					return {"_error": "bad length in %s" % message_name}
				span = [pos[0], pos[0] + length]
				pos[0] += length
			1:
				pos[0] += 8
				continue
			5:
				pos[0] += 4
				continue
			_:
				return {"_error": "bad wire type %d in %s" % [wire, message_name]}
		if fname == "":
			continue  # a field this client does not know: skipped
		var f: Dictionary = msg.fields[fname]
		var value: Variant = _value(f, wire, raw, bytes, span)
		if value is Dictionary and value.has("_error"):
			return value
		if f.repeated:
			out[fname].append(value)
		else:
			out[fname] = value
	return out


func _value(f: Dictionary, wire: int, raw: Variant, bytes: PackedByteArray, span: Array) -> Variant:
	var type: String = f.type
	match type:
		"int32":
			return _as_int32(int(raw))
		"uint32":
			return int(raw) & 0xffffffff
		"int64", "uint64":
			return int(raw)
		"sint32":
			var z := int(raw) & 0xffffffff
			return (z >> 1) ^ -(z & 1)
		"bool":
			return int(raw) != 0
		"string":
			return bytes.slice(span[0], span[1]).get_string_from_utf8()
		"bytes":
			return bytes.slice(span[0], span[1])
	if wire != 2:
		return {"_error": "message field with wire type %d" % wire}
	return _decode_range(type, bytes, span[0], span[1])


static func _as_int32(v: int) -> int:
	var low := v & 0xffffffff
	return low - 0x100000000 if low >= 0x80000000 else low


static func _default(type: String) -> Variant:
	match type:
		"string":
			return ""
		"bool":
			return false
		"bytes":
			return PackedByteArray()
	if type in SCALARS:
		return 0
	return {}


## Reads a varint at pos[0] and advances it; pos[1] becomes true on a truncated or over-long one.
static func _get_varint(bytes: PackedByteArray, pos: Array) -> int:
	var result := 0
	var shift := 0
	var i: int = pos[0]
	while i < bytes.size() and shift < 70:
		var b := bytes[i]
		i += 1
		if shift < 64:
			result |= (b & 0x7f) << shift
		if b & 0x80 == 0:
			pos[0] = i
			return result
		shift += 7
	pos[1] = true
	return 0


# --- Packet helpers ------------------------------------------------------------------------

## The oneof member a decoded Packet carries: [name, body dictionary], or ["", {}] when it has none.
func body_of(packet: Dictionary) -> Array:
	for name: String in messages.Packet.oneofs.body:
		if packet.has(name):
			return [name, packet[name]]
	return ["", {}]
