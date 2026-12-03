//! Fase 2 — Analizador léxico: AFD escrito a mano.
//!
//! Estados:  INICIO --letra--> PALABRA --letra--> PALABRA
//!           INICIO --dígito--> NUMERO --dígito--> NUMERO
//!           INICIO --'?'--> (token PREGUNTA)      INICIO --' '--> INICIO
//! Cualquier otro carácter (después de normalizar no debería existir) pasa a ERROR.
//! Los tokens llevan su posición en el texto normalizado y en el original.
const std = @import("std");
const u = @import("util.zig");
const Norm = @import("norm.zig").Norm;

pub const Clase = enum { palabra, numero, pregunta, error_ };

pub const Token = struct {
    clase: Clase,
    lexema: []const u8,
    ini: usize, // posición en el texto normalizado
    fin: usize,
    orig: usize, // posición en el texto original
    mayus: bool, // la primera letra era mayúscula
    acento: bool, // alguna letra traía tilde
};

const Estado = enum { inicio, palabra, numero };

pub fn analizar(n: Norm) []Token {
    var toks: u.List(Token) = .{};
    var est: Estado = .inicio;
    var ini: usize = 0;
    const t = n.texto;
    var i: usize = 0;
    // i == t.len procesa un "fin de entrada" que cierra el token pendiente
    while (i <= t.len) : (i += 1) {
        const ch: u8 = if (i < t.len) t[i] else ' ';
        const es_letra = std.ascii.isAlphabetic(ch);
        const es_digito = std.ascii.isDigit(ch);
        switch (est) {
            .inicio => {
                if (es_letra) {
                    est = .palabra;
                    ini = i;
                } else if (es_digito) {
                    est = .numero;
                    ini = i;
                } else if (ch == '?') {
                    toks.add(mk(n, .pregunta, i, i + 1));
                } else if (ch != ' ') {
                    toks.add(mk(n, .error_, i, i + 1));
                }
            },
            .palabra => {
                if (!es_letra) {
                    toks.add(mk(n, .palabra, ini, i));
                    est = .inicio;
                    i -= 1; // reprocesa el carácter en INICIO
                }
            },
            .numero => {
                if (!es_digito) {
                    toks.add(mk(n, .numero, ini, i));
                    est = .inicio;
                    i -= 1;
                }
            },
        }
    }
    return toks.slice();
}

fn mk(n: Norm, clase: Clase, ini: usize, fin: usize) Token {
    var ac = false;
    for (n.acento[ini..fin]) |a| ac = ac or a;
    return .{ .clase = clase, .lexema = n.texto[ini..fin], .ini = ini, .fin = fin, .orig = n.orig[ini], .mayus = n.mayus[ini], .acento = ac };
}
