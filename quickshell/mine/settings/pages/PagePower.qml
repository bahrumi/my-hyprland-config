// Pagina "Energia" (kit Set*): inatividade, senha de administrador (polkit), menu de energia, atualizacoes e cuidados do sistema,
// bateria. A tela de bloqueio fica em Bloqueio (PageLock).
import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Energia"
    subtitle: "Inatividade, menu de energia, atualizações e bateria"

    // ---- inatividade ----
    SetSection {
        title: "Inatividade"; icon: "sleep"
        subtitle: Settings.idleLock === 0 && Settings.idleScreenOff === 0 && Settings.idleSuspend === 0 ? "Tudo desligado" : "Vídeos e jogos que pedem tela acesa são respeitados"
        SetSlider { icon: "lock"; label: "Bloquear depois de"; from: 0; to: 60; unit: " min"; zeroLabel: "Nunca"; def: 0; value: Settings.idleLock; onMoved: v => Settings.idleLock = Math.round(v) }
        SetSlider { icon: "monitor"; label: "Apagar a tela depois de"; from: 0; to: 90; unit: " min"; zeroLabel: "Nunca"; def: 0; value: Settings.idleScreenOff; onMoved: v => Settings.idleScreenOff = Math.round(v) }
        SetSlider { icon: "sleep"; label: "Suspender depois de"; from: 0; to: 240; step: 5; unit: " min"; zeroLabel: "Nunca"; def: 0; value: Settings.idleSuspend; onMoved: v => Settings.idleSuspend = Math.round(v / 5) * 5 }
        SetRow { icon: "music"; label: "Não contar enquanto toca música"; description: "Música tocando segura o bloqueio, a tela e a suspensão"; checked: Settings.idleMedia; onToggled: on => Settings.idleMedia = on }
    }

    // ---- polkit ----
    SetSection {
        title: "Senha de administrador (polkit)"; icon: "shieldLock"
        subtitle: "Pedidos de permissão (montar disco, instalar) aparecem num cartão do shell"
        SetRow { icon: "lock"; label: "Usar sempre o shell para os pedidos de senha"; description: Settings.polkitOn ? "O shell atende sempre os pedidos de senha" : (SysAct.shellAgent ? "Já está em uso: nenhum outro programa de senha está rodando" : "O shell só assume quando nenhum outro programa de senha está rodando"); checked: Settings.polkitOn; onToggled: on => Settings.polkitOn = on }
        SetRow {
            visible: SysAct.shellAgent
            sub: true; label: Settings.polkitRegistered ? "Ativo: os pedidos vão aparecer aqui" : "Não deu para registrar"
            description: Settings.polkitRegistered ? "" : "Outro programa de senha de administrador já está rodando; feche-o para o shell assumir"
        }
    }

    // ---- menu de energia ----
    SetSection {
        title: "Menu de energia"; icon: "power"
        subtitle: "O botão no Início, o módulo Energia nas barras ou o atalho de teclado"
        SetRow { icon: "play"; label: "Abrir o menu"; UiButton { text: "Abrir"; kind: "accent"; onClicked: { Settings.settingsOpen = false; Power.menuOpen = true } } }
        SetSlider {
            icon: "timer"; label: "Confirmação antes de agir"
            description: Settings.powerConfirm > 0 ? "Uma contagem aparece no botão; clique de novo para agir na hora" : "A ação acontece no primeiro clique"
            from: 0; to: 10; unit: " s"; zeroLabel: "Sem contagem"; def: 3; value: Settings.powerConfirm; onMoved: v => Settings.powerConfirm = Math.round(v)
        }
        SetExpander {
            icon: "animation"; label: "Animação do menu"
            lazy: Component { SetBlock { sub: true; AnimPicker { target: "power"; width: parent.width } } }
        }
    }

    // ---- atualizacoes e cuidados do sistema ----
    SetSection {
        title: "Atualizações"; icon: "download"
        subtitle: SystemGuard.updates < 0 ? (SystemGuard.checking ? "Verificando…" : "Indisponível: falta o checkupdates (pacman-contrib)") : SystemGuard.updates === 0 ? "Sistema em dia" : SystemGuard.updates === 1 ? "1 atualização disponível" : SystemGuard.updates.toLocaleString(Qt.locale("pt_BR"), "f", 0) + " atualizações disponíveis"
        SetRow {
            icon: "refresh"; label: SystemGuard.checking ? "Verificando…" : "Verificar agora"
            description: Settings.updAur && SystemGuard.updAurN > 0 ? SystemGuard.updRepo + " do pacman e " + SystemGuard.updAurN + " do AUR" : ""
            UiButton { icon: "refresh"; text: "Verificar"; kind: "ghost"; enabled: !SystemGuard.checking; onClicked: SystemGuard.checkUpdates() }
            UiButton { icon: "download"; text: "Atualizar sistema"; kind: "ghost"; onClicked: SystemGuard.runUpdate() }
        }
        SetRow { icon: "package"; label: "Contar também o AUR"; description: "Usa o yay (ou o paru) junto com o pacman"; checked: Settings.updAur; onToggled: on => { Settings.updAur = on; SystemGuard.checkUpdates() } }
    }
    SetSection {
        title: "Sistema"; icon: "cog"
        subtitle: "Cuidados com atualizações e com outros programas de notificação"
        SetRow { icon: "power"; label: "Avisar antes de desligar numa atualização"; description: "Com o pacman, yay ou paru rodando, pede confirmação"; checked: Settings.sessionGuard; onToggled: on => Settings.sessionGuard = on }
        SetRow {
            icon: "bell"; label: "Outros programas de notificação"
            description: SystemGuard.conflicts.length ? "Rodando junto: " + SystemGuard.conflicts.join(", ") : "Nenhum conflito"
            UiButton { visible: SystemGuard.conflicts.length > 0; icon: "close"; text: "Encerrar os outros"; kind: "danger"; onClicked: { Quickshell.execDetached(["pkill", "-x", SystemGuard.conflicts.join("|")]); SystemGuard.conflicts = [] } }
            UiButton { icon: "refresh"; text: "Procurar"; kind: "ghost"; onClicked: SystemGuard.scan() }
        }
        SetRow { sub: true; label: "Encerrar sozinho ao iniciar"; checked: Settings.killConflicts; onToggled: on => Settings.killConflicts = on }
    }

    // ---- bateria (so em computadores com bateria) ----
    SetSection {
        visible: (Battery.present)
        title: "Bateria"; icon: "battery"
        subtitle: "Avisos e ações quando a carga fica baixa"
        SetRow { icon: "bell"; label: "Avisar com notificação"; checked: Settings.batNotify; onToggled: on => Settings.batNotify = on }
        SetSlider { icon: "batteryAlert"; label: "Nível de bateria baixa"; description: "Avisa quando a carga chega a esse valor"; from: 5; to: 50; unit: " %"; value: Settings.batLow; onMoved: v => { Settings.batLow = Math.round(v); if (Settings.batCritical > Settings.batLow) Settings.batCritical = Settings.batLow } }
        SetSlider { icon: "batteryAlert"; label: "Nível de bateria crítica"; description: "Último aviso, antes de a bateria acabar"; from: 1; to: Math.min(20, Settings.batLow); unit: " %"; value: Settings.batCritical; onMoved: v => Settings.batCritical = Math.round(v) }
    }

    // ---- avancado: um so bloco, no fim; cada grupo veio da secao de mesmo nome ----
    SetSection {
        title: "Avançado"; icon: "tune"
        subtitle: "Verificação de atualizações e cuidados da bateria"
        SetExpander {
            icon: "tune"; label: "Mais ajustes"; description: "Intervalo e aviso de pacotes, carga completa, carga crítica e aviso de periféricos"
            SetGroup { label: "Atualizações"
                SetSlider { sub: true; label: "Verificar a cada"; from: 1; to: 24; unit: " h"; value: Settings.updHours; onMoved: v => Settings.updHours = Math.round(v) }
                SetSlider { sub: true; label: "Avisar a partir de"; from: 0; to: 200; step: 5; unit: " pacotes"; zeroLabel: "Nunca"; value: Settings.updWarn; onMoved: v => Settings.updWarn = Math.round(v / 5) * 5 }
                SetSlider { sub: true; label: "Avisar em vermelho a partir de"; from: 0; to: 300; step: 5; unit: " pacotes"; zeroLabel: "Nunca"; value: Settings.updStrong; onMoved: v => Settings.updStrong = Math.round(v / 5) * 5 }
            }
            SetGroup { label: "Bateria"
                visible: Battery.present
                SetRow { sub: true; label: "Avisar quando carregar por completo"; checked: Settings.batFullNotify; onToggled: on => Settings.batFullNotify = on }
                SetRow { sub: true; label: "Suspender sozinho na carga crítica"; description: "Espera 30 segundos depois do aviso"; checked: Settings.batAutoSuspend; onToggled: on => Settings.batAutoSuspend = on }
                SetSlider { sub: true; label: "Aviso de mouse, teclado e fones"; description: "Avisa quando a bateria deles chega a esse valor"; from: 5; to: 50; unit: " %"; value: Settings.batPeripheralLow; onMoved: v => Settings.batPeripheralLow = Math.round(v) }
            }
        }
    }
}
