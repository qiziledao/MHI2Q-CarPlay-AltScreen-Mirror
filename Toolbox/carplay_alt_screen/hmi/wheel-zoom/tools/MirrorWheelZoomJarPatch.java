import org.objectweb.asm.ClassReader;
import org.objectweb.asm.ClassWriter;
import org.objectweb.asm.Opcodes;
import org.objectweb.asm.tree.AbstractInsnNode;
import org.objectweb.asm.tree.ClassNode;
import org.objectweb.asm.tree.InsnList;
import org.objectweb.asm.tree.InsnNode;
import org.objectweb.asm.tree.JumpInsnNode;
import org.objectweb.asm.tree.LabelNode;
import org.objectweb.asm.tree.MethodInsnNode;
import org.objectweb.asm.tree.MethodNode;
import org.objectweb.asm.tree.VarInsnNode;

import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;

public final class MirrorWheelZoomJarPatch {
    private static final String CLUSTER_SERVICE =
        "de/audi/tghu/navi/app/cluster/ClusterService";
    private static final String CONTROLLER =
        "com/luka/carplay/cluster/ClusterStateController";
    private static final String METHOD_NAME = "onMagnificationChanged";
    private static final String METHOD_DESC = "(I)V";
    private static final String BRIDGE =
        "com/luka/carplay/cluster/WheelZoomBridge";
    private static final String BRIDGE_METHOD = "onMagnificationChanged";

    private MirrorWheelZoomJarPatch() {}

    public static void main(String[] args) throws Exception {
        if (args.length < 2) {
            usage();
            System.exit(2);
        }
        if ("patch".equals(args[0]) && args.length == 3) {
            patch(Paths.get(args[1]), Paths.get(args[2]));
        } else if ("verify".equals(args[0]) && args.length == 2) {
            verify(Paths.get(args[1]));
        } else {
            usage();
            System.exit(2);
        }
    }

    private static void usage() {
        System.err.println(
            "usage: MirrorWheelZoomJarPatch patch <input.class> <output.class>");
        System.err.println(
            "       MirrorWheelZoomJarPatch verify <patched ClusterService.class>");
    }

    private static ClassNode read(Path path) throws Exception {
        ClassNode node = new ClassNode(Opcodes.ASM9);
        new ClassReader(Files.readAllBytes(path)).accept(node, 0);
        return node;
    }

    private static MethodNode findMethod(ClassNode node, String name, String desc) {
        for (MethodNode method : node.methods) {
            if (name.equals(method.name) && desc.equals(method.desc)) {
                return method;
            }
        }
        return null;
    }

    private static boolean hasBridgeCall(MethodNode method, String name, String desc) {
        for (AbstractInsnNode insn = method.instructions.getFirst();
             insn != null; insn = insn.getNext()) {
            if (insn instanceof MethodInsnNode) {
                MethodInsnNode call = (MethodInsnNode) insn;
                if (call.getOpcode() == Opcodes.INVOKESTATIC &&
                    BRIDGE.equals(call.owner) &&
                    name.equals(call.name) &&
                    desc.equals(call.desc)) {
                    return true;
                }
            }
        }
        return false;
    }

    private static AbstractInsnNode firstExecutable(MethodNode method) {
        for (AbstractInsnNode insn = method.instructions.getFirst();
             insn != null; insn = insn.getNext()) {
            if (insn.getOpcode() >= 0) return insn;
        }
        return null;
    }

    private static void patch(Path input, Path output) throws Exception {
        ClassNode node = read(input);
        if (CLUSTER_SERVICE.equals(node.name)) {
            patchClusterService(node);
        } else if (CONTROLLER.equals(node.name)) {
            patchController(node);
        } else {
            throw new IllegalStateException("unexpected class: " + node.name);
        }

        ClassWriter writer = new ClassWriter(0);
        node.accept(writer);
        Files.write(output, writer.toByteArray());

        verify(output);
    }

    private static void patchClusterService(ClassNode node) {
        MethodNode method = findMethod(node, METHOD_NAME, METHOD_DESC);
        if (method == null) {
            throw new IllegalStateException(
                "ClusterService.onMagnificationChanged(I)V is missing");
        }
        if (!hasBridgeCall(method, BRIDGE_METHOD, METHOD_DESC)) {
            InsnList call = new InsnList();
            call.add(new VarInsnNode(Opcodes.ILOAD, 1));
            call.add(new MethodInsnNode(
                Opcodes.INVOKESTATIC, BRIDGE, BRIDGE_METHOD, METHOD_DESC, false));

            AbstractInsnNode anchor = firstExecutable(method);
            if (anchor == null) method.instructions.add(call);
            else method.instructions.insertBefore(anchor, call);
            if (method.maxStack < 2) method.maxStack = 2;
        }
    }

    private static void patchController(ClassNode node) {
        MethodNode method = findMethod(
            node, "setCarPlaySessionActive", "(Z)V");
        if (method == null) {
            throw new IllegalStateException(
                "ClusterStateController.setCarPlaySessionActive(Z)V is missing");
        }
        if (hasBridgeCall(method, "logCarPlayLifecycle", "(Z)V")) return;

        AbstractInsnNode insertAfter = null;
        for (AbstractInsnNode insn = method.instructions.getFirst();
             insn != null; insn = insn.getNext()) {
            if (insn instanceof org.objectweb.asm.tree.FieldInsnNode) {
                org.objectweb.asm.tree.FieldInsnNode field =
                    (org.objectweb.asm.tree.FieldInsnNode) insn;
                if (field.getOpcode() == Opcodes.PUTSTATIC &&
                    CONTROLLER.equals(field.owner) &&
                    "carPlaySessionActive".equals(field.name)) {
                    insertAfter = insn;
                    break;
                }
            }
        }
        if (insertAfter == null) {
            throw new IllegalStateException(
                "carPlaySessionActive assignment is missing");
        }

        LabelNode active = new LabelNode();
        InsnList call = new InsnList();
        call.add(new VarInsnNode(Opcodes.ILOAD, 1));
        call.add(new MethodInsnNode(
            Opcodes.INVOKESTATIC, BRIDGE, "logCarPlayLifecycle", "(Z)V", false));
        call.add(new VarInsnNode(Opcodes.ILOAD, 1));
        call.add(new JumpInsnNode(Opcodes.IFNE, active));
        call.add(new MethodInsnNode(
            Opcodes.INVOKESTATIC, BRIDGE, "reset", "()V", false));
        call.add(active);
        method.instructions.insert(insertAfter, call);
        if (method.maxStack < 2) method.maxStack = 2;
    }

    private static void verify(Path input) throws Exception {
        ClassNode node = read(input);
        if (CLUSTER_SERVICE.equals(node.name)) {
            MethodNode method = findMethod(node, METHOD_NAME, METHOD_DESC);
            if (method == null ||
                !hasBridgeCall(method, BRIDGE_METHOD, METHOD_DESC)) {
                throw new IllegalStateException(
                    "wheel-zoom callback is not installed");
            }
            System.out.println("WHEEL_ZOOM_CALLBACK_VERIFY=PASS");
        } else if (CONTROLLER.equals(node.name)) {
            MethodNode method = findMethod(
                node, "setCarPlaySessionActive", "(Z)V");
            if (method == null ||
                !hasBridgeCall(method, "logCarPlayLifecycle", "(Z)V") ||
                !hasBridgeCall(method, "reset", "()V")) {
                throw new IllegalStateException(
                    "wheel-zoom lifecycle reset is not installed");
            }
            System.out.println("WHEEL_ZOOM_LIFECYCLE_VERIFY=PASS");
        } else {
            throw new IllegalStateException("unexpected class: " + node.name);
        }
    }
}
