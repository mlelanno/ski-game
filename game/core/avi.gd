class_name Avi
extends RefCounted
## Écrit une vidéo AVI : images JPEG (MJPEG) et son PCM 16 bits stéréo, entrelacés.
## Format lu partout sans rien installer ; un fichier s'arrête avant 2 Go, la limite de l'AVI simple.

const PLEIN := 1900000000

var chemin := ""
var images := 0
var echantillons := 0            ## par voie
var erreur := OK

var _f: FileAccess
var _taille := Vector2i.ZERO
var _cadence := 30
var _taux := 48000
var _index := PackedByteArray()
var _movi := 0
var _gros := 0                   ## plus grosse image (octets)
var _somme := 0


func ouvrir(fichier: String, taille: Vector2i, cadence: int, taux: int) -> Error:
	chemin = fichier
	_taille = taille
	_cadence = cadence
	_taux = taux
	_f = FileAccess.open(fichier, FileAccess.WRITE)
	erreur = OK if _f else FileAccess.get_open_error()
	if _f:
		_entete()
	return erreur


func plein() -> bool:
	return _f != null and _f.get_position() + _index.size() > PLEIN


func image(jpg: PackedByteArray) -> void:
	_bloc("00dc", jpg)
	images += 1
	_gros = maxi(_gros, jpg.size())


func son(pcm: PackedByteArray) -> void:
	if not pcm.is_empty():
		_bloc("01wb", pcm)
		echantillons += pcm.size() / 4


## Referme le fichier : index, puis tailles et durées de l'en-tête.
func fermer() -> Error:
	if _f == null:
		return erreur
	var fin := _f.get_position()
	_f.store_buffer("idx1".to_ascii_buffer())
	_f.store_32(_index.size())
	if not _f.store_buffer(_index):
		erreur = ERR_FILE_CANT_WRITE
	var total := _f.get_position()
	_f.seek(0)
	_entete()
	_f.seek(4)
	_f.store_32(total - 8)
	_f.seek(_movi - 8)
	_f.store_32(fin - _movi + 4)
	_f.close()
	_f = null
	return erreur


## Abandon : le fichier incomplet disparaît.
func jeter() -> void:
	if _f:
		_f.close()
		_f = null
	DirAccess.remove_absolute(ProjectSettings.globalize_path(chemin))


func _bloc(nom: String, d: PackedByteArray) -> void:
	if _f == null or erreur != OK:
		return
	var n := _index.size()
	_index.resize(n + 16)
	for i in 4:
		_index[n + i] = nom.unicode_at(i)
	_index.encode_u32(n + 4, 0x10)                      # chaque image se lit seule
	_index.encode_u32(n + 8, _f.get_position() - _movi + 4)
	_index.encode_u32(n + 12, d.size())
	_f.store_buffer(nom.to_ascii_buffer())
	_f.store_32(d.size())
	if not _f.store_buffer(d):
		erreur = ERR_FILE_CANT_WRITE                     # disque plein ou retiré
	if d.size() % 2:
		_f.store_8(0)
	_somme += d.size()


func _mot(s: String) -> void:
	_f.store_buffer(s.to_ascii_buffer())


func _suite(v: Array) -> void:
	for n: int in v:
		_f.store_32(n)


func _entete() -> void:
	var debit := int(_somme * float(_cadence) / maxi(images, 1))
	_mot("RIFF")
	_f.store_32(0)
	_mot("AVI LIST")
	_f.store_32(4 + 64 + 12 + 64 + 48 + 12 + 64 + 24)
	_mot("hdrlavih")
	_suite([56, roundi(1000000.0 / _cadence), debit, 0, 0x110, images, 0, 2, _gros, _taille.x, _taille.y, 0, 0, 0, 0])
	_mot("LIST")
	_f.store_32(4 + 64 + 48)
	_mot("strlstrh")
	_f.store_32(56)
	_mot("vidsMJPG")
	_suite([0, 0, 0, 1, _cadence, 0, images, _gros, 0xFFFFFFFF, 0, 0])
	_f.store_16(_taille.x)
	_f.store_16(_taille.y)
	_mot("strf")
	_suite([40, 40, _taille.x, _taille.y, 1 | 24 << 16])
	_mot("MJPG")
	_suite([_taille.x * _taille.y * 3, 0, 0, 0, 0])
	_mot("LIST")
	_f.store_32(4 + 64 + 24)
	_mot("strlstrh")
	_f.store_32(56)
	_mot("auds")
	_suite([0, 0, 0, 0, 4, _taux * 4, 0, echantillons, _taux * 4, 0xFFFFFFFF, 4, 0, 0])
	_mot("strf")
	_f.store_32(16)
	_f.store_16(1)
	_f.store_16(2)
	_f.store_32(_taux)
	_f.store_32(_taux * 4)
	_f.store_16(4)
	_f.store_16(16)
	_mot("LIST")
	_f.store_32(0)
	_mot("movi")
	_movi = _f.get_position()
